import QtQuick
import "services"

Item {
    width: 400
    height: 300
    Theme { id: theme }
    Component.onCompleted: {
        console.log("Theme:", theme);
        console.log("foreground:", theme.foreground);
    }
}
