pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    // Public color tokens (read-only consumers)
    property color foreground: sysPalette.windowText
    property color background: sysPalette.window
    property color surface: sysPalette.base
    property color border: sysPalette.mid
    property color muted: sysPalette.placeholderText
    property color accent: sysPalette.highlight
    property color urgent: "#f85149"
    property color success: "#2ea043"
    property color warning: "#d29922"

    property color startColor: "#2ea043"
    property color stopColor: "#f85149"

    // Hyprland appearance properties
    property int radius: 8
    property real surfaceAlpha: 1.0
    property bool blurEnabled: false
    readonly property string blurRule: "layerrule = blur, dockbar"

    // Typography & spacing relative to Qt system font point size
    readonly property string fontFamily: Qt.application.font.family && Qt.application.font.family.length > 0
                                         ? Qt.application.font.family
                                         : "monospace"
    readonly property real basePointSize: Qt.application.font.pointSize > 0
                                          ? Qt.application.font.pointSize
                                          : 10.0
    readonly property real fontSizeCaption: Math.max(7.0, basePointSize * 0.85)
    readonly property real fontSizeBody: basePointSize
    readonly property real fontSizeTitle: basePointSize * 1.15

    readonly property int spacingXs: 2
    readonly property int spacingSm: 4
    readonly property int spacingMd: 6
    readonly property int spacingLg: 8
    readonly property int spacingXl: 10

    property string generation: ""
    property bool ready: false
    property bool fallbackActive: true

    // Internal state
    property bool _hasHyprSuccess: false
    property bool _loggedColorsMissing: false
    property bool _loggedHyprError: false
    property bool _watcherUnhealthy: false
    property int _activePathIndex: 0

    readonly property string _homeDir: Quickshell.env("HOME") || ""
    readonly property string _xdgState: Quickshell.env("XDG_STATE_HOME") || (_homeDir + "/.local/state")
    readonly property var _colorPaths: [
        _xdgState + "/omarchy/current/theme/colors.toml",
        _homeDir + "/.config/omarchy/current/theme/colors.toml"
    ]
    readonly property string _generationPath: _xdgState + "/omarchy/current/theme.generation"

    property SystemPalette _sysPalette: SystemPalette {
        id: sysPalette
        colorGroup: SystemPalette.Active
    }

    function _linearize(channel) {
        return channel <= 0.03928
                ? channel / 12.92
                : Math.pow((channel + 0.055) / 1.055, 2.4);
    }

    function _luminance(c) {
        return 0.2126 * _linearize(c.r)
             + 0.7152 * _linearize(c.g)
             + 0.0722 * _linearize(c.b);
    }

    function contrastRatio(c1, c2) {
        var l1 = _luminance(c1);
        var l2 = _luminance(c2);
        var hi = Math.max(l1, l2);
        var lo = Math.min(l1, l2);
        return (hi + 0.05) / (lo + 0.05);
    }

    function _blendColor(c1, c2, t) {
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * t,
            c1.g + (c2.g - c1.g) * t,
            c1.b + (c2.b - c1.b) * t,
            c1.a
        );
    }

    function ensureContrast(fg, bg, minRatio) {
        if (contrastRatio(fg, bg) >= minRatio) {
            return fg;
        }
        var black = Qt.rgba(0, 0, 0, fg.a);
        var white = Qt.rgba(1, 1, 1, fg.a);
        var target = contrastRatio(white, bg) >= contrastRatio(black, bg) ? white : black;
        if (contrastRatio(target, bg) < minRatio) {
            return target;
        }
        var lo = 0.0;
        var hi = 1.0;
        for (var i = 0; i < 12; ++i) {
            var mid = (lo + hi) * 0.5;
            if (contrastRatio(_blendColor(fg, target, mid), bg) >= minRatio) {
                hi = mid;
            } else {
                lo = mid;
            }
        }
        return _blendColor(fg, target, hi);
    }

    function _isValidHexColor(val) {
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(val);
    }

    function _applyFallbackPalette() {
        fallbackActive = true;
        var bg = sysPalette.window;
        var surf = sysPalette.base;
        background = bg;
        surface = surf;
        foreground = ensureContrast(ensureContrast(sysPalette.windowText, surf, 4.5), bg, 4.5);
        muted = ensureContrast(sysPalette.placeholderText, surf, 4.5);
        border = sysPalette.mid;
        accent = sysPalette.highlight;
        urgent = ensureContrast("#f85149", surf, 4.5);
        success = ensureContrast("#2ea043", surf, 4.5);
        warning = ensureContrast("#d29922", surf, 4.5);
        startColor = ensureContrast("#2ea043", surf, 3.0);
        stopColor = ensureContrast("#f85149", surf, 3.0);
        ready = true;
    }

    function _parseColorsToml(text) {
        if (!text || text.trim().length === 0) {
            _applyFallbackPalette();
            return;
        }
        var parsed = {};
        var lines = text.split(/\r?\n/);
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i].trim();
            if (line.length === 0 || line[0] === "#" || line[0] === "[") {
                continue;
            }
            var eq = line.indexOf("=");
            if (eq <= 0) {
                continue;
            }
            var key = line.slice(0, eq).trim();
            var rawVal = line.slice(eq + 1).trim();
            // Strip inline comments outside quotes if present
            if ((rawVal[0] === "\"" || rawVal[0] === "'")) {
                var q = rawVal[0];
                var endQ = rawVal.indexOf(q, 1);
                if (endQ > 1) {
                    rawVal = rawVal.slice(1, endQ).trim();
                }
            }
            if (_isValidHexColor(rawVal)) {
                parsed[key] = rawVal;
            }
        }

        if (Object.keys(parsed).length === 0) {
            _applyFallbackPalette();
            return;
        }

        fallbackActive = false;
        var bgCol = Qt.color(parsed["background"] || sysPalette.window);
        var surfCol = Qt.color(parsed["darker_background"] || parsed["dark_background"] || parsed["background"] || sysPalette.base);
        var fgRaw = Qt.color(parsed["foreground"] || sysPalette.windowText);
        var mutedRaw = Qt.color(parsed["muted"] || parsed["foreground"] || sysPalette.placeholderText);
        var borderCol = Qt.color(parsed["selection"] || parsed["muted"] || sysPalette.mid);
        var accentCol = Qt.color(parsed["accent"] || sysPalette.highlight);
        var urgentRaw = Qt.color(parsed["red"] || "#f85149");
        var successRaw = Qt.color(parsed["green"] || "#2ea043");
        var warningRaw = Qt.color(parsed["yellow"] || "#d29922");

        background = bgCol;
        surface = surfCol;
        foreground = ensureContrast(ensureContrast(fgRaw, surfCol, 4.5), bgCol, 4.5);
        muted = ensureContrast(mutedRaw, surfCol, 4.5);
        border = borderCol;
        accent = accentCol;
        urgent = ensureContrast(urgentRaw, surfCol, 4.5);
        success = ensureContrast(successRaw, surfCol, 4.5);
        warning = ensureContrast(warningRaw, surfCol, 4.5);
        startColor = ensureContrast("#2ea043", surfCol, 3.0);
        stopColor = ensureContrast("#f85149", surfCol, 3.0);
        ready = true;
    }

    function refreshHyprland() {
        if (!hyprRoundingProc.running) hyprRoundingProc.running = true;
        if (!hyprOpacityProc.running) hyprOpacityProc.running = true;
        if (!hyprBlurProc.running) hyprBlurProc.running = true;
    }

    function reloadTheme() {
        _activePathIndex = 0;
        colorsFile.path = _colorPaths[0];
        colorsFile.reload();
        generationFile.reload();
        refreshHyprland();
    }

    property FileView _colorsFile: FileView {
        id: colorsFile
        path: root._colorPaths[0]
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            root._watcherUnhealthy = false;
            root._loggedColorsMissing = false;
            root._parseColorsToml(colorsFile.text());
        }
        onFileChanged: {
            colorsFile.reload();
        }
        onLoadFailed: function(error) {
            if (root._activePathIndex + 1 < root._colorPaths.length) {
                root._activePathIndex += 1;
                colorsFile.path = root._colorPaths[root._activePathIndex];
                colorsFile.reload();
                return;
            }
            root._watcherUnhealthy = true;
            if (!root._loggedColorsMissing) {
                root._loggedColorsMissing = true;
                console.warn("dockbar Theme: colors.toml unavailable, using SystemPalette fallback");
            }
            root._applyFallbackPalette();
        }
    }

    property FileView _generationFile: FileView {
        id: generationFile
        path: root._generationPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            root._watcherUnhealthy = false;
            var gen = (generationFile.text() || "").trim();
            if (gen !== root.generation) {
                root.generation = gen;
                root._activePathIndex = 0;
                colorsFile.path = root._colorPaths[0];
                colorsFile.reload();
            }
        }
        onFileChanged: {
            generationFile.reload();
        }
        onLoadFailed: {
            root._watcherUnhealthy = true;
        }
    }

    property Connections _hyprConnections: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && event.name === "configreloaded") {
                root.reloadTheme();
            }
        }
    }

    // 30 s fallback re-read only while file watching is unavailable/unhealthy
    property Timer _watchFallbackTimer: Timer {
        interval: 30000
        repeat: true
        running: root._watcherUnhealthy
        onTriggered: {
            root.reloadTheme();
        }
    }

    property Process _hyprRoundingProc: Process {
        id: hyprRoundingProc
        command: ["hyprctl", "-j", "getoption", "decoration:rounding"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var obj = JSON.parse(text);
                    if (typeof obj.int === "number" && isFinite(obj.int)) {
                        root.radius = Math.max(0, Math.round(obj.int));
                        root._hasHyprSuccess = true;
                    }
                } catch (e) {
                    if (!root._loggedHyprError) {
                        root._loggedHyprError = true;
                        console.warn("dockbar Theme: malformed hyprctl rounding JSON");
                    }
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 && !root._hasHyprSuccess) {
                root.radius = 8;
            }
        }
    }

    property Process _hyprOpacityProc: Process {
        id: hyprOpacityProc
        command: ["hyprctl", "-j", "getoption", "decoration:active_opacity"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var obj = JSON.parse(text);
                    if (typeof obj.float === "number" && isFinite(obj.float)) {
                        root.surfaceAlpha = obj.float;
                        root._hasHyprSuccess = true;
                    }
                } catch (e) {
                    if (!root._loggedHyprError) {
                        root._loggedHyprError = true;
                        console.warn("dockbar Theme: malformed hyprctl active_opacity JSON");
                    }
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 && !root._hasHyprSuccess) {
                root.surfaceAlpha = 1.0;
            }
        }
    }

    property Process _hyprBlurProc: Process {
        id: hyprBlurProc
        command: ["hyprctl", "-j", "getoption", "decoration:blur:enabled"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var obj = JSON.parse(text);
                    if (typeof obj.int === "number") {
                        root.blurEnabled = obj.int !== 0;
                        root._hasHyprSuccess = true;
                    } else if (typeof obj.set === "boolean") {
                        root.blurEnabled = obj.set;
                        root._hasHyprSuccess = true;
                    }
                } catch (e) {
                    if (!root._loggedHyprError) {
                        root._loggedHyprError = true;
                        console.warn("dockbar Theme: malformed hyprctl blur JSON");
                    }
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 && !root._hasHyprSuccess) {
                root.blurEnabled = false;
            }
        }
    }

    Component.onCompleted: {
        _applyFallbackPalette();
        reloadTheme();
    }
}
