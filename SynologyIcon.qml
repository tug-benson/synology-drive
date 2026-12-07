import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: root
  property real iconSize: Style.space(12)
  property color color: Commons.Color.foreground
  property real opacityValue: 1.0
  width: iconSize
  height: iconSize
  // Synology Drive glyph using text icon - box with sync arrows
  Text {
    anchors.centerIn: parent
    text: "󰆓"
    color: root.color
    opacity: root.opacityValue
    font.family: Style.font.family
    font.pixelSize: root.iconSize
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
  }
}
