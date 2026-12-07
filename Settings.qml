import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    // Public validated placement fields (data-model.md Placement)
    property string screenName: ""
    property string anchor: "bottomRight"
    property int marginX: 24
    property int marginY: 24
    property int cardWidth: 420
    property int cardHeight: 560

    property bool _loggedInvalid: false
    readonly property var _validAnchors: ["topLeft", "topRight", "bottomLeft", "bottomRight"]

    function _applyValidated() {
        var s = typeof adapter.screenName === "string" ? adapter.screenName.trim() : "";
        var a = typeof adapter.anchor === "string" ? adapter.anchor.trim() : "";
        var mx = Number(adapter.marginX);
        var my = Number(adapter.marginY);
        var w = Number(adapter.width);
        var h = Number(adapter.height);

        var valid = true;
        if (_validAnchors.indexOf(a) === -1) {
            a = "bottomRight";
            valid = false;
        }
        if (!isFinite(mx) || mx < 0) {
            mx = 24;
            valid = false;
        }
        if (!isFinite(my) || my < 0) {
            my = 24;
            valid = false;
        }
        if (!isFinite(w) || w <= 0) {
            w = 420;
            valid = false;
        }
        if (!isFinite(h) || h <= 0) {
            h = 560;
            valid = false;
        }

        if (!valid && !_loggedInvalid) {
            _loggedInvalid = true;
            console.warn("dockbar Settings: invalid settings.json value(s), falling back to defaults");
        }

        screenName = s;
        anchor = a;
        marginX = Math.round(mx);
        marginY = Math.round(my);
        cardWidth = Math.round(w);
        cardHeight = Math.round(h);
    }

    FileView {
        id: settingsFile
        path: Quickshell.shellDir + "/settings.json"
        preload: true
        watchChanges: false
        printErrors: false

        adapter: JsonAdapter {
            id: adapter
            property string screenName: ""
            property string anchor: "bottomRight"
            property int marginX: 24
            property int marginY: 24
            property int width: 420
            property int height: 560
        }

        onLoaded: {
            root._applyValidated();
        }
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound) {
                settingsFile.writeAdapter();
            }
            root._applyValidated();
        }
    }
}
