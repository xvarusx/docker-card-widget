import QtQuick
import "services"

Item {
    width: 400
    height: 300
    DockerService { id: ds }
    Component.onCompleted: {
        console.log("DockerService:", ds);
    }
}
