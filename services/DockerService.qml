import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // Public models (read-only to UI consumers)
    property ListModel containers: ListModel {}
    property ListModel stacks: ListModel {}
    property ListModel images: ListModel {}
    property ListModel networks: ListModel {}
    property ListModel volumes: ListModel {}

    // Public service state
    property string availability: "loading" // loading | available | daemonDown | permissionDenied | error
    property var availabilityError: null    // { message, operation, retryAvailable } | null
    property bool streamConnected: false
    readonly property string mode: Quickshell.env("MOCK_DOCKER") === "1" ? "mock" : "live"
    readonly property string mockScenario: Quickshell.env("MOCK_SCENARIO") || "populated"
    property real lastRefreshAt: 0

    // Public signals
    signal availabilityStateChanged(string state, string message)
    signal refreshed(string tab)
    signal actionStateChanged(string targetId, string state)
    signal actionFailed(string targetId, string message)
    signal streamStateChanged(bool connected)

    // Internal constants & frozen allowlist (Constitution Principle I / research R13)
    readonly property var _allow: Object.freeze({
        startContainer: function(id)  { return ["docker", "start", id]; },
        stopContainer:  function(id)  { return ["docker", "stop", id]; },
        startStack:     function(p)   { return ["docker", "compose", "-p", p, "start"]; },
        stopStack:      function(p)   { return ["docker", "compose", "-p", p, "stop"]; },
        ps:             function()    { return ["docker", "ps", "-a", "--format", "{{json .}}"]; },
        images:         function()    { return ["docker", "images", "--format", "{{json .}}"]; },
        networks:       function()    { return ["docker", "network", "ls", "--format", "{{json .}}"]; },
        volumes:        function()    { return ["docker", "volume", "ls", "--format", "{{json .}}"]; },
        composeLs:      function()    { return ["docker", "compose", "ls", "-a", "--format", "json"]; },
        inspect:        function(ids) { return ["docker", "inspect"].concat(ids); },
        events:         function()    { return ["docker", "events", "--format", "{{json .}}"]; },
        info:           function()    { return ["docker", "info"]; }
    })

    readonly property int _actionTimeoutMs: 15000
    readonly property int _readTimeoutMs: 15000
    readonly property int _debounceMs: 300
    readonly property int _unhealthyReconcileMs: 30000
    readonly property int _maxErrorHistory: 50
    readonly property int _maxActionErrorChars: 120
    readonly property int _inspectChunkSize: 100

    // Internal raw caches & state
    property var _rawContainers: []
    property var _inspectById: ({})
    property var _rawComposeStacks: []
    property var _rawImages: []
    property var _rawNetworks: []
    property var _rawVolumes: []
    property var _containerActionErrors: ({})
    property var _stackActionErrors: ({})
    property var _errorHistory: []
    property int _droppedMalformedCount: 0

    // Stderr buffers for process error handling (must be at root level for root._xxx access)
    property string _psErrBuf: ""
    property string _imgErrBuf: ""
    property string _netErrBuf: ""
    property string _volErrBuf: ""

    // Refresh coordination
    property bool _refreshInFlight: false
    property bool _refreshQueued: false
    property string _lastFailedOperation: "all"
    property var _inspectQueue: []
    property var _pendingEventActorIds: ({})
    property var _pendingEventTargets: ({ containers: false, images: false, networks: false, volumes: false, all: false })
    property int _streamBackoffMs: 1000
    property bool _startingUp: true

    // Action queue state
    property int _nextRequestId: 1
    property var _actionQueue: []
    property var _activeAction: null
    property var _fallbackIds: []
    property string _fallbackComposeError: ""
    property bool _inFallbackMode: false

    // Mock state
    property var _mockDelayedCfg: ({ delayMs: 300, failIds: [], timeoutIds: [], exitImmediatelyIds: [] })
    property var _mockEventLines: []
    property int _mockEventIndex: 0
    property var _mockInspectRaw: []

    // -------------------------------------------------------------------------
    // Public API
    // -------------------------------------------------------------------------

    function refreshAll() {
        if (mode === "mock") {
            _loadMockScenario();
            return;
        }
        if (_refreshInFlight) {
            _refreshQueued = true;
            return;
        }
        _runFullLiveRefresh();
    }

    function refreshTab(tab) {
        if (mode === "mock") {
            _rebuildAllModels();
            refreshed(tab);
            return;
        }
        if (availability === "daemonDown" || availability === "permissionDenied") {
            _probeInfo("info");
            return;
        }
        if (tab === "containers" || tab === "stacks") {
            _startTargetedContainerRefresh([]);
        } else if (tab === "images") {
            if (!imagesProc.running) {
                _imgLines = [];
                imagesProc.command = _allow.images();
                imagesProc.running = true;
            }
        } else if (tab === "networks") {
            if (!networksProc.running) {
                _netLines = [];
                networksProc.command = _allow.networks();
                networksProc.running = true;
            }
        } else if (tab === "volumes") {
            if (!volumesProc.running) {
                _volLines = [];
                volumesProc.command = _allow.volumes();
                volumesProc.running = true;
            }
        } else {
            refreshAll();
        }
    }

    function retryLastRead() {
        var op = _lastFailedOperation || "all";
        if (availability === "error") {
            availabilityError = null;
        }
        if (op === "images" || op === "networks" || op === "volumes" || op === "containers" || op === "stacks") {
            if (mode === "mock") {
                _loadMockScenario();
            } else {
                refreshTab(op);
            }
        } else {
            refreshAll();
        }
    }

    function clearActionError(targetId) {
        if (_containerActionErrors[targetId]) {
            delete _containerActionErrors[targetId];
            _rebuildContainersAndStacks();
        }
        if (_stackActionErrors[targetId]) {
            delete _stackActionErrors[targetId];
            _rebuildContainersAndStacks();
        }
    }

    function startContainer(id) {
        _enqueueContainerAction("startContainer", id, "start");
    }

    function stopContainer(id) {
        _enqueueContainerAction("stopContainer", id, "stop");
    }

    function startStack(project) {
        _enqueueStackAction("startStack", project, "start");
    }

    function stopStack(project) {
        _enqueueStackAction("stopStack", project, "stop");
    }

    // -------------------------------------------------------------------------
    // Validation & Formatting Helpers
    // -------------------------------------------------------------------------

    function isValidIdentifier(val) {
        if (typeof val !== "string" || val.length === 0 || val[0] === "-") {
            return false;
        }
        return /^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/.test(val);
    }

    function lookupAvailableAction(state) {
        switch (state) {
        case "created":
        case "exited":
            return "start";
        case "running":
        case "paused":
        case "restarting":
            return "stop";
        case "dead":
        case "removing":
        case "unknown":
        default:
            return "none";
        }
    }

    function _normalizeContainerState(rawState) {
        var s = (rawState || "").toLowerCase().trim();
        switch (s) {
        case "created":
        case "running":
        case "paused":
        case "restarting":
        case "exited":
        case "dead":
        case "removing":
            return s;
        default:
            return "unknown";
        }
    }

    function _truncateError(text, suffix) {
        var line = "";
        if (typeof text === "string") {
            var lines = text.split(/\r?\n/);
            for (var i = 0; i < lines.length; ++i) {
                var trimmed = lines[i].trim();
                if (trimmed.length > 0) {
                    line = trimmed;
                    break;
                }
            }
        }
        if (line.length === 0) {
            line = "Action failed";
        }
        if (suffix && suffix.length > 0) {
            var sep = " (" + suffix + ")";
            var maxMain = Math.max(12, _maxActionErrorChars - sep.length);
            if (line.length > maxMain) {
                line = line.slice(0, maxMain - 1) + "…";
            }
            line = line + sep;
        }
        if (line.length > _maxActionErrorChars) {
            line = line.slice(0, _maxActionErrorChars - 1) + "…";
        }
        return line;
    }

    function _recordError(targetId, message) {
        if (_errorHistory.length >= _maxErrorHistory) {
            _errorHistory.shift();
        }
        _errorHistory.push({
            at: Date.now(),
            targetId: targetId,
            message: message
        });
    }

    function _parseIsoMs(iso) {
        if (!iso || typeof iso !== "string" || iso.indexOf("0001-01-01") === 0) {
            return -1;
        }
        var ms = Date.parse(iso);
        return isNaN(ms) ? -1 : ms;
    }

    function _formatPortsSummary(rawPorts) {
        if (!rawPorts || typeof rawPorts !== "string" || rawPorts.trim().length === 0) {
            return "none";
        }
        var parts = rawPorts.split(",");
        var cleaned = [];
        for (var i = 0; i < parts.length; ++i) {
            var p = parts[i].trim();
            if (p.length > 0) {
                cleaned.push(p);
            }
        }
        if (cleaned.length === 0) {
            return "none";
        }
        if (cleaned.length <= 3) {
            return cleaned.join(", ");
        }
        return cleaned.slice(0, 3).join(", ") + " +" + (cleaned.length - 3);
    }

    function _classifyDockerFailure(stderr, operation) {
        var msg = (stderr || "").toLowerCase();
        var first = _truncateError(stderr || ("Failed to read " + operation), "");
        if (msg.indexOf("permission denied") !== -1) {
            _setAvailability("permissionDenied", {
                message: first,
                operation: operation,
                retryAvailable: false
            });
            return "permissionDenied";
        }
        if (msg.indexOf("cannot connect to the docker daemon") !== -1
                || msg.indexOf("is the docker daemon running") !== -1
                || msg.indexOf("no such file or directory") !== -1
                || msg.indexOf("connection refused") !== -1) {
            _setAvailability("daemonDown", {
                message: first,
                operation: operation,
                retryAvailable: false
            });
            return "daemonDown";
        }
        _lastFailedOperation = operation;
        _setAvailability("error", {
            message: first,
            operation: operation,
            retryAvailable: true
        });
        return "error";
    }

    function _setAvailability(nextState, errObj) {
        var changed = (availability !== nextState)
                || ((availabilityError ? availabilityError.message : "") !== (errObj ? errObj.message : ""));
        availability = nextState;
        availabilityError = errObj || null;
        if (changed) {
            availabilityStateChanged(nextState, errObj ? errObj.message : "");
        }
    }

    function _firstContainerName(namesRaw) {
        if (!namesRaw || typeof namesRaw !== "string") {
            return "";
        }
        var parts = namesRaw.split(",");
        return parts[0].replace(/^\//, "").trim();
    }

    // -------------------------------------------------------------------------
    // Parsers (shared by live CLI output and fixture files)
    // -------------------------------------------------------------------------

    function _parseNdjson(text, rowHandler) {
        var results = [];
        if (!text || typeof text !== "string") {
            return results;
        }
        var lines = text.split(/\r?\n/);
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            try {
                var obj = JSON.parse(line);
                var mapped = rowHandler(obj);
                if (mapped !== null && mapped !== undefined) {
                    results.push(mapped);
                }
            } catch (e) {
                _droppedMalformedCount += 1;
                console.warn("dockbar DockerService: dropped malformed JSON line (" + _droppedMalformedCount + " total)");
            }
        }
        return results;
    }

    function _parsePsObject(obj) {
        if (!obj || !isValidIdentifier(obj.ID)) {
            _droppedMalformedCount += 1;
            console.warn("dockbar DockerService: dropped container with missing/invalid ID");
            return null;
        }
        var st = _normalizeContainerState(obj.State);
        return {
            id: obj.ID,
            name: _firstContainerName(obj.Names) || obj.ID,
            image: obj.Image || "",
            state: st,
            statusText: obj.Status || st,
            runningFor: obj.RunningFor || "",
            portsRaw: obj.Ports || "",
            portsText: _formatPortsSummary(obj.Ports),
            availableAction: lookupAvailableAction(st)
        };
    }

    function _parseComposeLsJson(text) {
        if (!text || text.trim().length === 0) {
            return [];
        }
        try {
            var arr = JSON.parse(text);
            return Array.isArray(arr) ? arr : [];
        } catch (e) {
            _droppedMalformedCount += 1;
            console.warn("dockbar DockerService: dropped malformed compose ls JSON");
            return [];
        }
    }

    function _ingestInspectJson(text) {
        if (!text || text.trim().length === 0) {
            return;
        }
        try {
            var arr = JSON.parse(text);
            if (!Array.isArray(arr)) {
                return;
            }
            for (var i = 0; i < arr.length; ++i) {
                var item = arr[i];
                if (!item || typeof item.Id !== "string") {
                    continue;
                }
                var fullId = item.Id;
                var shortId = fullId.slice(0, 12);
                var labels = (item.Config && item.Config.Labels) ? item.Config.Labels : {};
                var mounts = Array.isArray(item.Mounts) ? item.Mounts : [];
                var volNames = [];
                for (var m = 0; m < mounts.length; ++m) {
                    if (mounts[m] && mounts[m].Type === "volume" && mounts[m].Name) {
                        volNames.push(mounts[m].Name);
                    }
                }
                var netsObj = (item.NetworkSettings && item.NetworkSettings.Networks) ? item.NetworkSettings.Networks : {};
                var netNames = Object.keys(netsObj);
                var stateObj = item.State || {};
                var parsed = {
                    fullId: fullId,
                    shortId: shortId,
                    imageId: item.Image || "",
                    labels: labels,
                    composeProject: labels["com.docker.compose.project"] || "",
                    composeService: labels["com.docker.compose.service"] || "",
                    volumeNames: volNames,
                    networkNames: netNames,
                    startedAt: _parseIsoMs(stateObj.StartedAt),
                    finishedAt: _parseIsoMs(stateObj.FinishedAt),
                    exitCode: typeof stateObj.ExitCode === "number" ? stateObj.ExitCode : -1
                };
                _inspectById[shortId] = parsed;
                _inspectById[fullId] = parsed;
            }
        } catch (e) {
            _droppedMalformedCount += 1;
            console.warn("dockbar DockerService: malformed inspect JSON");
        }
    }

    function _parseImageObject(obj) {
        if (!obj || typeof obj.ID !== "string") {
            return null;
        }
        var repo = obj.Repository || "<none>";
        var tag = obj.Tag || "<none>";
        var disp = (repo === "<none>" && tag === "<none>") ? "<untagged>" : (repo + ":" + tag);
        var count = parseInt(obj.Containers, 10);
        if (isNaN(count)) {
            count = -1;
        }
        return {
            key: obj.ID,
            id: obj.ID,
            shortId: obj.ID.replace(/^sha256:/, "").slice(0, 12),
            repository: repo,
            tag: tag,
            displayName: disp,
            size: obj.Size || "0B",
            createdAt: obj.CreatedAt || "",
            rawContainerCount: count
        };
    }

    function _parseNetworkObject(obj) {
        if (!obj || typeof obj.Name !== "string") {
            return null;
        }
        return {
            key: obj.ID || obj.Name,
            id: obj.ID || obj.Name,
            name: obj.Name,
            driver: obj.Driver || "",
            scope: obj.Scope || ""
        };
    }

    function _parseVolumeObject(obj) {
        if (!obj || typeof obj.Name !== "string") {
            return null;
        }
        return {
            key: obj.Name,
            name: obj.Name,
            driver: obj.Driver || "",
            mountpoint: obj.Mountpoint || ""
        };
    }

    // -------------------------------------------------------------------------
    // Model Building & Stable Key Diffing (research R6)
    // -------------------------------------------------------------------------

    function _pendingForTarget(methodPrefix, targetId) {
        if (_activeAction && _activeAction.targetId === targetId
                && _activeAction.method.indexOf(methodPrefix) !== -1) {
            return _activeAction.method.indexOf("start") === 0 ? "start" : "stop";
        }
        for (var i = 0; i < _actionQueue.length; ++i) {
            var q = _actionQueue[i];
            if (q.targetId === targetId && q.method.indexOf(methodPrefix) !== -1) {
                return q.method.indexOf("start") === 0 ? "start" : "stop";
            }
        }
        return "";
    }

    function _containerSortGroup(state) {
        if (state === "running" || state === "restarting") return 0;
        if (state === "paused") return 1;
        return 2; // created, exited, dead, removing, unknown
    }

    function _syncListModel(model, rows) {
        var desiredIndexByKey = {};
        for (var i = 0; i < rows.length; ++i) {
            desiredIndexByKey[rows[i].key] = i;
        }
        // Remove rows no longer present
        for (var r = model.count - 1; r >= 0; --r) {
            var existingKey = model.get(r).key;
            if (desiredIndexByKey[existingKey] === undefined) {
                model.remove(r);
            }
        }
        // Insert, move, and update in desired sorted order
        for (var idx = 0; idx < rows.length; ++idx) {
            var row = rows[idx];
            var foundAt = -1;
            for (var scan = idx; scan < model.count; ++scan) {
                if (model.get(scan).key === row.key) {
                    foundAt = scan;
                    break;
                }
            }
            if (foundAt === -1) {
                model.insert(idx, row);
            } else {
                if (foundAt !== idx) {
                    model.move(foundAt, idx, 1);
                }
                model.set(idx, row);
            }
        }
    }

    function _rebuildContainersAndStacks() {
        var containerRows = [];
        var stackMap = {};

        for (var i = 0; i < _rawContainers.length; ++i) {
            var c = _rawContainers[i];
            var insp = _inspectById[c.id] || _inspectById[c.id.slice(0, 12)] || null;
            var proj = insp ? insp.composeProject : "";
            var svc = insp ? insp.composeService : "";

            containerRows.push({
                key: c.id,
                id: c.id,
                name: c.name,
                image: c.image,
                state: c.state,
                statusText: c.statusText,
                runningFor: c.runningFor,
                portsRaw: c.portsRaw,
                portsText: c.portsText,
                composeProject: proj,
                composeService: svc,
                imageId: insp ? insp.imageId : "",
                startedAt: insp ? insp.startedAt : -1,
                finishedAt: insp ? insp.finishedAt : -1,
                exitCode: insp ? insp.exitCode : -1,
                availableAction: c.availableAction,
                pendingAction: _pendingForTarget("Container", c.id),
                actionError: _containerActionErrors[c.id] || ""
            });

            if (proj && proj !== "_" && proj.length > 0) {
                if (!stackMap[proj]) {
                    stackMap[proj] = {
                        name: proj,
                        services: {},
                        fallbackCount: 0,
                        runningServices: {},
                        runningFallback: 0,
                        configFiles: "",
                        fileAvailable: false,
                        containerIds: []
                    };
                }
                var entry = stackMap[proj];
                entry.containerIds.push(c.id);
                if (svc && svc.length > 0) {
                    entry.services[svc] = true;
                    if (c.state === "running") {
                        entry.runningServices[svc] = true;
                    }
                } else {
                    entry.fallbackCount += 1;
                    if (c.state === "running") {
                        entry.runningFallback += 1;
                    }
                }
            }
        }

        containerRows.sort(function(a, b) {
            var ga = _containerSortGroup(a.state);
            var gb = _containerSortGroup(b.state);
            if (ga !== gb) return ga - gb;
            return a.name.localeCompare(b.name);
        });
        _syncListModel(containers, containerRows);

        // Augment with docker compose ls
        for (var s = 0; s < _rawComposeStacks.length; ++s) {
            var cs = _rawComposeStacks[s];
            if (!cs || !cs.Name || cs.Name === "_") continue;
            if (stackMap[cs.Name]) {
                stackMap[cs.Name].configFiles = cs.ConfigFiles || "";
                stackMap[cs.Name].fileAvailable = Boolean(cs.ConfigFiles && cs.ConfigFiles.trim().length > 0);
            }
        }

        var stackRows = [];
        var projNames = Object.keys(stackMap).sort(function(a, b) { return a.localeCompare(b); });
        for (var k = 0; k < projNames.length; ++k) {
            var pName = projNames[k];
            var st = stackMap[pName];
            var svcCount = Object.keys(st.services).length + st.fallbackCount;
            var runCount = Object.keys(st.runningServices).length + st.runningFallback;
            var aggState = "stopped";
            if (runCount > 0 && runCount === svcCount) {
                aggState = "running";
            } else if (runCount > 0) {
                aggState = "partial";
            }
            var validName = isValidIdentifier(pName);
            var errMsg = _stackActionErrors[pName] || (validName ? "" : "Invalid project name");
            stackRows.push({
                key: pName,
                name: pName,
                serviceCount: svcCount,
                runningCount: runCount,
                state: aggState,
                configFiles: st.configFiles,
                fileAvailable: st.fileAvailable,
                nameValid: validName,
                startAllowed: validName && (runCount < svcCount),
                stopAllowed: validName && (runCount > 0),
                pendingAction: _pendingForTarget("Stack", pName),
                actionError: errMsg
            });
        }
        _syncListModel(stacks, stackRows);
        refreshed("containers");
        refreshed("stacks");
    }

    function _rebuildReadOnlyInventories() {
        // Cross-reference maps from inspect
        var usedImageIds = {};
        var usedVolumes = {};
        var networkCounts = {};

        for (var i = 0; i < _rawContainers.length; ++i) {
            var cid = _rawContainers[i].id;
            var insp = _inspectById[cid] || _inspectById[cid.slice(0, 12)];
            if (!insp) continue;
            if (insp.imageId) {
                usedImageIds[insp.imageId] = (usedImageIds[insp.imageId] || 0) + 1;
                usedImageIds[insp.imageId.replace(/^sha256:/, "").slice(0, 12)] = (usedImageIds[insp.imageId.replace(/^sha256:/, "").slice(0, 12)] || 0) + 1;
            }
            for (var v = 0; v < insp.volumeNames.length; ++v) {
                usedVolumes[insp.volumeNames[v]] = true;
            }
            for (var n = 0; n < insp.networkNames.length; ++n) {
                var net = insp.networkNames[n];
                networkCounts[net] = (networkCounts[net] || 0) + 1;
            }
        }

        var imageRows = [];
        for (var im = 0; im < _rawImages.length; ++im) {
            var img = _rawImages[im];
            var cCount = img.rawContainerCount;
            var inUse = false;
            if (cCount >= 0) {
                inUse = cCount > 0;
            } else {
                var matched = usedImageIds[img.id] || usedImageIds[img.shortId] || 0;
                cCount = matched;
                inUse = matched > 0;
            }
            imageRows.push({
                key: img.key,
                id: img.shortId,
                fullId: img.id,
                repository: img.repository,
                tag: img.tag,
                displayName: img.displayName,
                size: img.size,
                createdAt: img.createdAt,
                containerCount: Math.max(0, cCount),
                inUse: inUse
            });
        }
        imageRows.sort(function(a, b) { return a.displayName.localeCompare(b.displayName); });
        _syncListModel(images, imageRows);
        refreshed("images");

        var netRows = [];
        for (var ne = 0; ne < _rawNetworks.length; ++ne) {
            var nw = _rawNetworks[ne];
            var attached = networkCounts[nw.name] || 0;
            netRows.push({
                key: nw.key,
                id: nw.id,
                name: nw.name,
                driver: nw.driver,
                scope: nw.scope,
                attachedCount: attached,
                inUse: attached > 0
            });
        }
        netRows.sort(function(a, b) { return a.name.localeCompare(b.name); });
        _syncListModel(networks, netRows);
        refreshed("networks");

        var volRows = [];
        for (var vo = 0; vo < _rawVolumes.length; ++vo) {
            var vl = _rawVolumes[vo];
            var volUsed = Boolean(usedVolumes[vl.name]);
            volRows.push({
                key: vl.key,
                name: vl.name,
                driver: vl.driver,
                mountpoint: vl.mountpoint,
                inUse: volUsed
            });
        }
        volRows.sort(function(a, b) { return a.name.localeCompare(b.name); });
        _syncListModel(volumes, volRows);
        refreshed("volumes");
    }

    function _rebuildAllModels() {
        _rebuildContainersAndStacks();
        _rebuildReadOnlyInventories();
        lastRefreshAt = Date.now();
    }

    // -------------------------------------------------------------------------
    // Action Execution & Queue
    // -------------------------------------------------------------------------

    function _isDuplicatePending(targetId) {
        if (_activeAction && _activeAction.targetId === targetId) return true;
        for (var i = 0; i < _actionQueue.length; ++i) {
            if (_actionQueue[i].targetId === targetId) return true;
        }
        return false;
    }

    function _findContainerRow(id) {
        for (var i = 0; i < containers.count; ++i) {
            var r = containers.get(i);
            if (r.id === id) return r;
        }
        return null;
    }

    function _findStackRow(name) {
        for (var i = 0; i < stacks.count; ++i) {
            var r = stacks.get(i);
            if (r.name === name) return r;
        }
        return null;
    }

    function _enqueueContainerAction(method, id, expectedAction) {
        if (!isValidIdentifier(id)) {
            _recordError(id || "", "invalid identifier");
            actionFailed(id || "", "invalid identifier");
            return;
        }
        var row = _findContainerRow(id);
        if (!row) {
            _recordError(id, "container not found");
            actionFailed(id, "container not found");
            return;
        }
        if (row.availableAction !== expectedAction) {
            var msg = "action not available in state " + row.state;
            _containerActionErrors[id] = _truncateError(msg, "");
            _recordError(id, _containerActionErrors[id]);
            _rebuildContainersAndStacks();
            actionFailed(id, _containerActionErrors[id]);
            return;
        }
        if (_isDuplicatePending(id)) {
            return;
        }
        delete _containerActionErrors[id];
        _actionQueue.push({
            requestId: _nextRequestId++,
            method: method,
            targetId: id,
            state: "queued",
            error: null
        });
        actionStateChanged(id, "queued");
        _rebuildContainersAndStacks();
        _pumpActionQueue();
    }

    function _enqueueStackAction(method, project, kind) {
        if (!isValidIdentifier(project)) {
            _recordError(project || "", "invalid identifier");
            actionFailed(project || "", "invalid identifier");
            return;
        }
        var row = _findStackRow(project);
        if (!row) {
            _recordError(project, "stack not found");
            actionFailed(project, "stack not found");
            return;
        }
        if ((kind === "start" && !row.startAllowed) || (kind === "stop" && !row.stopAllowed)) {
            var msg = "action not available in state " + row.state;
            _stackActionErrors[project] = _truncateError(msg, "");
            _recordError(project, _stackActionErrors[project]);
            _rebuildContainersAndStacks();
            actionFailed(project, _stackActionErrors[project]);
            return;
        }
        if (_isDuplicatePending(project)) {
            return;
        }
        delete _stackActionErrors[project];
        _actionQueue.push({
            requestId: _nextRequestId++,
            method: method,
            targetId: project,
            state: "queued",
            error: null
        });
        actionStateChanged(project, "queued");
        _rebuildContainersAndStacks();
        _pumpActionQueue();
    }

    function _pumpActionQueue() {
        if (_activeAction || _actionQueue.length === 0) {
            return;
        }
        _activeAction = _actionQueue.shift();
        _activeAction.state = "running";
        _inFallbackMode = false;
        _fallbackIds = [];
        _fallbackComposeError = "";
        actionStateChanged(_activeAction.targetId, "running");
        _rebuildContainersAndStacks();

        if (mode === "mock") {
            _runMockAction(_activeAction);
            return;
        }

        _actionStderr = "";
        actionProc.command = _allow[_activeAction.method](_activeAction.targetId);
        actionWatchdog.restart();
        actionProc.running = true;
    }

    function _isComposeMissingError(stderr) {
        var s = (stderr || "").toLowerCase();
        return s.indexOf("no configuration file") !== -1
            || s.indexOf("can't find a suitable configuration file") !== -1
            || s.indexOf("no such file or directory") !== -1
            || s.indexOf("does not exist") !== -1
            || s.indexOf("no resources found") !== -1;
    }

    function _collectFallbackIdsForStack(project, isStart) {
        var ids = [];
        for (var i = 0; i < containers.count; ++i) {
            var c = containers.get(i);
            if (c.composeProject !== project) continue;
            if (!isValidIdentifier(c.id)) continue;
            if (isStart && c.state !== "running" && c.availableAction === "start") {
                ids.push(c.id);
            } else if (!isStart && c.availableAction === "stop") {
                ids.push(c.id);
            }
        }
        return ids;
    }

    function _runNextFallbackContainer() {
        if (!_activeAction || _fallbackIds.length === 0) {
            _finishActiveAction(true, "");
            return;
        }
        var cid = _fallbackIds.shift();
        var cmdKey = _activeAction.method === "startStack" ? "startContainer" : "stopContainer";
        _actionStderr = "";
        actionProc.command = _allow[cmdKey](cid);
        actionWatchdog.restart();
        actionProc.running = true;
    }

    function _finishActiveAction(succeeded, errMsg) {
        actionWatchdog.stop();
        if (!_activeAction) return;
        var req = _activeAction;
        _activeAction = null;
        _inFallbackMode = false;
        _fallbackIds = [];

        if (succeeded) {
            req.state = "succeeded";
            actionStateChanged(req.targetId, "succeeded");
            if (req.method.indexOf("Container") !== -1) {
                delete _containerActionErrors[req.targetId];
            } else {
                delete _stackActionErrors[req.targetId];
            }
        } else {
            req.state = "failed";
            req.error = errMsg;
            if (req.method.indexOf("Container") !== -1) {
                _containerActionErrors[req.targetId] = errMsg;
            } else {
                _stackActionErrors[req.targetId] = errMsg;
            }
            _recordError(req.targetId, errMsg);
            actionStateChanged(req.targetId, "failed");
            actionFailed(req.targetId, errMsg);
        }

        // Reconcile against actual Docker state (FR-023)
        if (mode === "mock") {
            _rebuildAllModels();
        } else if (req.method.indexOf("Container") !== -1) {
            _startTargetedContainerRefresh([req.targetId]);
        } else {
            _startTargetedContainerRefresh([]);
        }
        _pumpActionQueue();
    }

    // -------------------------------------------------------------------------
    // Live CLI Read Pipeline & Event Stream
    // -------------------------------------------------------------------------

    property string _psBuf: ""
    property string _imgBuf: ""
    property string _netBuf: ""
    property string _volBuf: ""
    property string _composeBuf: ""
    property string _inspectBuf: ""
    property string _infoErrBuf: ""
    property string _actionStderr: ""

    property var _imgLines: []
    property var _netLines: []
    property var _volLines: []

    property bool _psDone: false
    property bool _composeDone: false
    property bool _imagesDone: false
    property bool _networksDone: false
    property bool _volumesDone: false

    function _runFullLiveRefresh() {
        _refreshInFlight = true;
        _refreshQueued = false;
        _psDone = false;
        _composeDone = false;
        _imagesDone = false;
        _networksDone = false;
        _volumesDone = false;
        _psBuf = "";
        _composeBuf = "";
        _imgBuf = "";
        _netBuf = "";
        _volBuf = "";

        psProc.command = _allow.ps();
        composeProc.command = _allow.composeLs();
        imagesProc.command = _allow.images();
        networksProc.command = _allow.networks();
        volumesProc.command = _allow.volumes();

        psProc.running = true;
        composeProc.running = true;
        imagesProc.running = true;
        networksProc.running = true;
        volumesProc.running = true;
    }

    function _startTargetedContainerRefresh(targetIds) {
        _psDone = false;
        _composeDone = false;
        _psBuf = "";
        _composeBuf = "";
        psProc.command = _allow.ps();
        composeProc.command = _allow.composeLs();
        if (!psProc.running) psProc.running = true;
        if (!composeProc.running) composeProc.running = true;
    }

    function _checkFullReadsComplete() {
        if (_psDone && _composeDone) {
            // Queue inspect for any container IDs
            var ids = [];
            for (var i = 0; i < _rawContainers.length; ++i) {
                ids.push(_rawContainers[i].id);
            }
            if (ids.length > 0 && !inspectProc.running) {
                _inspectQueue = [];
                for (var c = 0; c < ids.length; c += _inspectChunkSize) {
                    _inspectQueue.push(ids.slice(c, c + _inspectChunkSize));
                }
                _runNextInspectChunk();
            } else {
                _rebuildContainersAndStacks();
                if (!_refreshInFlight || (_imagesDone && _networksDone && _volumesDone)) {
                    _rebuildReadOnlyInventories();
                    _setAvailability("available", null);
                    lastRefreshAt = Date.now();
                    _finishFullRefreshCycle();
                }
            }
        }
        if (_refreshInFlight && _psDone && _composeDone && _imagesDone && _networksDone && _volumesDone && _inspectQueue.length === 0 && !inspectProc.running) {
            _rebuildAllModels();
            _setAvailability("available", null);
            _finishFullRefreshCycle();
        }
    }

    function _finishFullRefreshCycle() {
        _refreshInFlight = false;
        _startingUp = false;
        if (_refreshQueued) {
            _refreshQueued = false;
            _runFullLiveRefresh();
        }
    }

    function _runNextInspectChunk() {
        if (_inspectQueue.length === 0) {
            _rebuildAllModels();
            if (!_refreshInFlight || (_imagesDone && _networksDone && _volumesDone)) {
                _setAvailability("available", null);
                _finishFullRefreshCycle();
            }
            return;
        }
        var chunk = _inspectQueue.shift();
        _inspectBuf = "";
        inspectProc.command = _allow.inspect(chunk);
        inspectProc.running = true;
    }

    function _probeInfo(operation) {
        if (infoProc.running) return;
        _lastFailedOperation = operation || "info";
        _infoErrBuf = "";
        infoProc.command = _allow.info();
        infoProc.running = true;
    }

    function _startEventStream() {
        if (mode === "mock") {
            streamConnected = true;
            streamStateChanged(true);
            mockEventsTimer.start();
            return;
        }
        if (eventsProc.running) return;
        eventsProc.command = _allow.events();
        eventsProc.running = true;
        streamConnected = true;
        streamStateChanged(true);
        _streamBackoffMs = 1000;
    }

    function _handleEventLine(line) {
        if (!line || line.trim().length === 0) return;
        try {
            var ev = JSON.parse(line);
            var act = (ev.Action || "").toLowerCase();
            // Filter noisy exec_* and health_status events (research R5)
            if (act.indexOf("exec_") === 0 || act.indexOf("health_status") === 0) {
                return;
            }
            var t = (ev.Type || "").toLowerCase();
            var actorId = (ev.Actor && ev.Actor.ID) ? ev.Actor.ID : "";
            if (t === "container") {
                _pendingEventTargets.containers = true;
                if (actorId) _pendingEventActorIds[actorId] = true;
            } else if (t === "image") {
                _pendingEventTargets.images = true;
            } else if (t === "network") {
                _pendingEventTargets.networks = true;
            } else if (t === "volume") {
                _pendingEventTargets.volumes = true;
            } else {
                _pendingEventTargets.all = true;
            }
            eventDebounceTimer.restart();
        } catch (e) {
            // Ignore malformed event lines
        }
    }

    // Processes
    property Process _infoProc: Process {
        id: infoProc
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._infoErrBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                _setAvailability("available", null);
                _startEventStream();
                refreshAll();
            } else {
                _classifyDockerFailure(root._infoErrBuf, root._lastFailedOperation);
            }
        }
    }

    property Process _psProc: Process {
        id: psProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._psBuf = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._psErrBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._rawContainers = root._parseNdjson(root._psBuf, root._parsePsObject);
                root._psDone = true;
                root._checkFullReadsComplete();
            } else {
                root._refreshInFlight = false;
                root._probeInfo("containers");
            }
        }
    }

    property Process _composeProc: Process {
        id: composeProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._composeBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._rawComposeStacks = root._parseComposeLsJson(root._composeBuf);
            } else {
                root._rawComposeStacks = [];
            }
            root._composeDone = true;
            root._checkFullReadsComplete();
        }
    }

    property Process _inspectProc: Process {
        id: inspectProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._inspectBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._ingestInspectJson(root._inspectBuf);
            }
            root._runNextInspectChunk();
        }
    }

    property Process _imagesProc: Process {
        id: imagesProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._imgBuf = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._imgErrBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._rawImages = root._parseNdjson(root._imgBuf, root._parseImageObject);
                root._imagesDone = true;
                if (!root._refreshInFlight) {
                    root._rebuildReadOnlyInventories();
                } else {
                    root._checkFullReadsComplete();
                }
            } else {
                root._refreshInFlight = false;
                root._probeInfo("images");
            }
        }
    }

    property Process _networksProc: Process {
        id: networksProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._netBuf = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._netErrBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._rawNetworks = root._parseNdjson(root._netBuf, root._parseNetworkObject);
                root._networksDone = true;
                if (!root._refreshInFlight) {
                    root._rebuildReadOnlyInventories();
                } else {
                    root._checkFullReadsComplete();
                }
            } else {
                root._refreshInFlight = false;
                root._probeInfo("networks");
            }
        }
    }

    property Process _volumesProc: Process {
        id: volumesProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._volBuf = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._volErrBuf = text
        }
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root._rawVolumes = root._parseNdjson(root._volBuf, root._parseVolumeObject);
                root._volumesDone = true;
                if (!root._refreshInFlight) {
                    root._rebuildReadOnlyInventories();
                } else {
                    root._checkFullReadsComplete();
                }
            } else {
                root._refreshInFlight = false;
                root._probeInfo("volumes");
            }
        }
    }

    property Process _actionProc: Process {
        id: actionProc
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._actionStderr = text
        }
        onExited: function(exitCode) {
            actionWatchdog.stop();
            if (!root._activeAction) return;

            if (exitCode === 0) {
                if (root._inFallbackMode) {
                    root._runNextFallbackContainer();
                } else {
                    root._finishActiveAction(true, "");
                }
                return;
            }

            var errTxt = root._actionStderr || ("Command exited with status " + exitCode);
            if (!root._inFallbackMode
                    && (root._activeAction.method === "startStack" || root._activeAction.method === "stopStack")
                    && root._isComposeMissingError(errTxt)) {
                var isStart = root._activeAction.method === "startStack";
                var fbIds = root._collectFallbackIdsForStack(root._activeAction.targetId, isStart);
                if (fbIds.length > 0) {
                    root._inFallbackMode = true;
                    root._fallbackComposeError = errTxt;
                    root._fallbackIds = fbIds;
                    root._runNextFallbackContainer();
                    return;
                }
            }

            if (root._inFallbackMode) {
                var annotated = root._truncateError(root._fallbackComposeError, "fallback also failed");
                root._finishActiveAction(false, annotated);
                return;
            }

            // Detect daemon down or permission denied mid-action (spec Edge Case L234-235)
            var lower = errTxt.toLowerCase();
            if (lower.indexOf("permission denied") !== -1
                    || lower.indexOf("cannot connect to the docker daemon") !== -1
                    || lower.indexOf("is the docker daemon running") !== -1) {
                root._probeInfo(root._activeAction.method);
            }
            root._finishActiveAction(false, root._truncateError(errTxt, ""));
        }
    }

    property Process _eventsProc: Process {
        id: eventsProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                root._handleEventLine(line);
            }
        }
        onExited: function() {
            if (root.mode === "mock") return;
            if (root.streamConnected) {
                root.streamConnected = false;
                root.streamStateChanged(false);
            }
            streamReconnectTimer.interval = root._streamBackoffMs;
            root._streamBackoffMs = Math.min(30000, root._streamBackoffMs * 2);
            streamReconnectTimer.restart();
        }
    }

    // Timers
    property Timer _actionWatchdog: Timer {
        id: actionWatchdog
        interval: root._actionTimeoutMs
        repeat: false
        onTriggered: {
            if (actionProc.running) {
                actionProc.signal(15);
                actionProc.running = false;
            }
            if (root._inFallbackMode) {
                root._finishActiveAction(false, root._truncateError(root._fallbackComposeError || "timed out", "fallback also failed"));
            } else {
                root._finishActiveAction(false, "timed out");
            }
        }
    }

    property Timer _eventDebounceTimer: Timer {
        id: eventDebounceTimer
        interval: root._debounceMs
        repeat: false
        onTriggered: {
            var targets = root._pendingEventTargets;
            root._pendingEventTargets = { containers: false, images: false, networks: false, volumes: false, all: false };
            root._pendingEventActorIds = {};

            if (targets.all) {
                root.refreshAll();
                return;
            }
            if (targets.containers) root.refreshTab("containers");
            if (targets.images) root.refreshTab("images");
            if (targets.networks) root.refreshTab("networks");
            if (targets.volumes) root.refreshTab("volumes");
        }
    }

    property Timer _streamReconnectTimer: Timer {
        id: streamReconnectTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.mode === "mock") return;
            if (root.availability === "available") {
                root._startEventStream();
                root.refreshAll();
            } else {
                root._probeInfo("events");
            }
        }
    }

    // 30 s slow reconciliation fallback ONLY while stream is unhealthy (or daemonDown auto-recovery)
    property Timer _unhealthyReconcileTimer: Timer {
        interval: root._unhealthyReconcileMs
        repeat: true
        running: root.mode === "live" && (!root.streamConnected || root.availability === "daemonDown")
        onTriggered: {
            if (root.availability === "daemonDown") {
                root._probeInfo("info");
            } else if (!root.streamConnected && root.availability === "available") {
                root.refreshAll();
            }
        }
    }

    // -------------------------------------------------------------------------
    // Fixture Mode (MOCK_DOCKER=1)
    // -------------------------------------------------------------------------

    function _fixtureBaseFor(kind) {
        var base = Quickshell.shellDir + "/fixtures/";
        if (mockScenario === "empty") return base + "empty/";
        if (mockScenario === "malformed" && kind === "containers") return base + "malformed/";
        if (mockScenario === "delayed" && kind === "action") return base + "delayed/";
        return base + "populated/";
    }

    function _loadMockScenario() {
        _droppedMalformedCount = 0;
        if (mockScenario === "daemon-down" || mockScenario === "permission-denied" || mockScenario === "generic") {
            mockErrorFile.path = Quickshell.shellDir + "/fixtures/errors/" + mockScenario + ".json";
            mockErrorFile.reload();
            return;
        }
        // FileView paths are set via property bindings, they will load automatically
        mockEventsFile.path = Quickshell.shellDir + "/fixtures/populated/events.json";
        mockEventsFile.reload();

        if (mockScenario === "delayed") {
            mockDelayedFile.path = Quickshell.shellDir + "/fixtures/delayed/action.json";
            mockDelayedFile.reload();
        } else {
            _mockDelayedCfg = { delayMs: 300, failIds: [], timeoutIds: [], exitImmediatelyIds: [] };
        }
    }

    property int _mockLoadedMask: 0
    function _maybeCommitMockScenario() {
        // Wait until all 6 core files have settled (63 = bits 0..5)
        if (_mockLoadedMask !== 63) return;
        _ingestInspectJson(_mockInspectText);
        _rebuildAllModels();
        _setAvailability("available", null);
        _startEventStream();
    }

    property string _mockInspectText: ""

    property FileView _mockErrorFile: FileView {
        id: mockErrorFile
        preload: false
        printErrors: false
        onLoaded: {
            try {
                var obj = JSON.parse(mockErrorFile.text());
                root._classifyDockerFailure(obj.stderr || "Mock failure", obj.operation || "containers");
            } catch (e) {
                root._classifyDockerFailure("Malformed mock error fixture", "containers");
            }
        }
        onLoadFailed: {
            root._classifyDockerFailure("Mock error fixture unreadable", "containers");
        }
    }

    property FileView _mockContainersFile: FileView {
        id: mockContainersFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("containers") + "containers.json"
            : ""
        printErrors: false
        onLoaded: {
            root._rawContainers = root._parseNdjson(mockContainersFile.text(), root._parsePsObject);
            root._mockLoadedMask |= 1;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._rawContainers = []; root._mockLoadedMask |= 1; root._maybeCommitMockScenario(); }
    }

    property FileView _mockInspectFile: FileView {
        id: mockInspectFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("inspect") + "inspect.json"
            : ""
        printErrors: false
        onLoaded: {
            root._mockInspectText = mockInspectFile.text();
            root._mockLoadedMask |= 2;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._mockInspectText = "[]"; root._mockLoadedMask |= 2; root._maybeCommitMockScenario(); }
    }

    property FileView _mockStacksFile: FileView {
        id: mockStacksFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("stacks") + "stacks.json"
            : ""
        printErrors: false
        onLoaded: {
            root._rawComposeStacks = root._parseComposeLsJson(mockStacksFile.text());
            root._mockLoadedMask |= 4;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._rawComposeStacks = []; root._mockLoadedMask |= 4; root._maybeCommitMockScenario(); }
    }

    property FileView _mockImagesFile: FileView {
        id: mockImagesFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("images") + "images.json"
            : ""
        printErrors: false
        onLoaded: {
            root._rawImages = root._parseNdjson(mockImagesFile.text(), root._parseImageObject);
            root._mockLoadedMask |= 8;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._rawImages = []; root._mockLoadedMask |= 8; root._maybeCommitMockScenario(); }
    }

    property FileView _mockNetworksFile: FileView {
        id: mockNetworksFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("networks") + "networks.json"
            : ""
        printErrors: false
        onLoaded: {
            root._rawNetworks = root._parseNdjson(mockNetworksFile.text(), root._parseNetworkObject);
            root._mockLoadedMask |= 16;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._rawNetworks = []; root._mockLoadedMask |= 16; root._maybeCommitMockScenario(); }
    }

    property FileView _mockVolumesFile: FileView {
        id: mockVolumesFile
        preload: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
        path: mode === "mock" && mockScenario !== "daemon-down" && mockScenario !== "permission-denied" && mockScenario !== "generic"
            ? _fixtureBaseFor("volumes") + "volumes.json"
            : ""
        printErrors: false
        onLoaded: {
            root._rawVolumes = root._parseNdjson(mockVolumesFile.text(), root._parseVolumeObject);
            root._mockLoadedMask |= 32;
            root._maybeCommitMockScenario();
        }
        onLoadFailed: { root._rawVolumes = []; root._mockLoadedMask |= 32; root._maybeCommitMockScenario(); }
    }

    property FileView _mockEventsFile: FileView {
        id: mockEventsFile
        preload: false
        printErrors: false
        onLoaded: {
            var lines = (mockEventsFile.text() || "").split(/\r?\n/);
            root._mockEventLines = lines.filter(function(l) { return l.trim().length > 0; });
            root._mockEventIndex = 0;
        }
    }

    property FileView _mockDelayedFile: FileView {
        id: mockDelayedFile
        preload: false
        printErrors: false
        onLoaded: {
            try {
                root._mockDelayedCfg = JSON.parse(mockDelayedFile.text());
            } catch (e) {
                root._mockDelayedCfg = { delayMs: 3500, failIds: [], timeoutIds: [], exitImmediatelyIds: [] };
            }
        }
    }

    property Timer _mockActionTimer: Timer {
        id: mockActionTimer
        repeat: false
        onTriggered: {
            if (!root._activeAction) return;
            var req = root._activeAction;
            var cfg = root._mockDelayedCfg || {};
            if (Array.isArray(cfg.timeoutIds) && cfg.timeoutIds.indexOf(req.targetId) !== -1) {
                root._finishActiveAction(false, "timed out");
                return;
            }
            if (Array.isArray(cfg.failIds) && cfg.failIds.indexOf(req.targetId) !== -1) {
                root._finishActiveAction(false, "Mock daemon refused action on " + req.targetId);
                return;
            }
            // Mutate in-memory fixture state
            var isStart = req.method.indexOf("start") === 0;
            if (req.method.indexOf("Container") !== -1) {
                for (var i = 0; i < root._rawContainers.length; ++i) {
                    if (root._rawContainers[i].id === req.targetId) {
                        var exitsImmediately = Array.isArray(cfg.exitImmediatelyIds) && cfg.exitImmediatelyIds.indexOf(req.targetId) !== -1;
                        var nextState = (isStart && !exitsImmediately) ? "running" : "exited";
                        root._rawContainers[i].state = nextState;
                        root._rawContainers[i].statusText = nextState === "running" ? "Up 1 second" : "Exited (0) just now";
                        root._rawContainers[i].availableAction = root.lookupAvailableAction(nextState);
                    }
                }
            } else {
                for (var j = 0; j < root._rawContainers.length; ++j) {
                    var cid = root._rawContainers[j].id;
                    var insp = root._inspectById[cid];
                    if (!insp || insp.composeProject !== req.targetId) continue;
                    var nextSt = isStart ? "running" : "exited";
                    root._rawContainers[j].state = nextSt;
                    root._rawContainers[j].statusText = isStart ? "Up 1 second" : "Exited (0) just now";
                    root._rawContainers[j].availableAction = root.lookupAvailableAction(nextSt);
                }
            }
            root._finishActiveAction(true, "");
        }
    }

    function _runMockAction(req) {
        var delay = (_mockDelayedCfg && typeof _mockDelayedCfg.delayMs === "number")
                    ? _mockDelayedCfg.delayMs : 300;
        mockActionTimer.interval = Math.max(50, delay);
        mockActionTimer.restart();
    }

    property Timer _mockEventsTimer: Timer {
        id: mockEventsTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (root._mockEventIndex < root._mockEventLines.length) {
                root._handleEventLine(root._mockEventLines[root._mockEventIndex]);
                root._mockEventIndex += 1;
                if (root._mockEventIndex < root._mockEventLines.length) {
                    mockEventsTimer.restart();
                }
            }
        }
    }

    Component.onCompleted: {
        if (mode === "mock") {
            _loadMockScenario();
        } else {
            _probeInfo("info");
        }
    }
}
