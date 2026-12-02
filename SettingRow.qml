import QtQuick
import qs.Commons as Commons

Rectangle {
    id: root
    property string label: ""
    property bool checked: false
    property bool exclusive: false
    signal toggled()

    activeFocusOnTab: true
    implicitHeight: Commons.Style.space(30)
    color: mouse.containsMouse || activeFocus
        ? Commons.Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent)
        : "transparent"
    radius: Commons.Style.cornerRadius
    Behavior on color { ColorAnimation { duration: Commons.Style.duration(60) } }

    PlainText {
        anchors.left: parent.left
        anchors.leftMargin: Commons.Style.space(8)
        anchors.right: indicator.left
        anchors.rightMargin: Commons.Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: Commons.Style.font.bodySmall
    }

    Rectangle {
        id: indicator
        anchors.right: parent.right
        anchors.rightMargin: Commons.Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        width: Commons.Style.space(14)
        height: width
        radius: root.exclusive ? width / 2 : Math.min(Commons.Style.cornerRadius, Commons.Style.space(2))
        color: root.checked ? Qt.alpha(Commons.Color.accent, 0.13) : "transparent"
        border.width: Commons.Style.spacing.hairline
        border.color: root.checked ? Commons.Color.accent : Qt.alpha(Commons.Color.popups.text, 0.45)
        Behavior on color { ColorAnimation { duration: Commons.Style.duration(60) } }
        Behavior on border.color { ColorAnimation { duration: Commons.Style.duration(60) } }

        Rectangle {
            visible: root.exclusive && root.checked
            anchors.centerIn: parent
            width: Commons.Style.space(6)
            height: width
            radius: width / 2
            color: Commons.Color.accent
        }

        PlainText {
            visible: !root.exclusive && root.checked
            anchors.centerIn: parent
            text: "✓"
            color: Commons.Color.accent
            font.pixelSize: Commons.Style.font.caption
        }
    }

    Keys.onSpacePressed: root.toggled()
    Keys.onReturnPressed: root.toggled()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus()
            root.toggled()
        }
    }
}
