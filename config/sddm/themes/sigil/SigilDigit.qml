import QtQuick

// Single rolling digit slot for SigilClock (no inline component — hot-reload safe).
Item {
    id: digitSlot
    property string digit: "0"
    property string fontFamily: "sans-serif"
    property int pixelSize: 72
    property color textColor: "#f0f3fc"

    property string _cur: ""
    property string _prev: ""
    property real _anim: 1.0

    signal rolled(real localCenterX, real localCenterY)

    clip: true

    onDigitChanged: {
        if (_cur === "") {
            _cur = digit;
            _anim = 1.0;
            return;
        }
        if (digit === _cur) return;
        _prev = _cur;
        _cur = digit;
        rollAnim.restart();
        rolled(width * 0.5, height * 0.5);
    }

    NumberAnimation {
        id: rollAnim
        target: digitSlot
        property: "_anim"
        from: 0.0
        to: 1.0
        duration: 380
        easing.type: Easing.OutCubic
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: digitSlot._prev
        visible: digitSlot._anim < 0.99 && digitSlot._prev !== ""
        font.family: digitSlot.fontFamily
        font.pixelSize: digitSlot.pixelSize
        font.weight: Font.ExtraLight
        color: digitSlot.textColor
        opacity: Math.max(0, 1.0 - digitSlot._anim * 1.15)
        y: (parent.height - height) * 0.5 - digitSlot._anim * (digitSlot.height * 0.36)
        scale: 1.0 - digitSlot._anim * 0.14
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: digitSlot._cur
        font.family: digitSlot.fontFamily
        font.pixelSize: digitSlot.pixelSize
        font.weight: Font.ExtraLight
        color: digitSlot.textColor
        opacity: Math.min(1.0, digitSlot._anim * 1.2)
        y: (parent.height - height) * 0.5 + (1.0 - digitSlot._anim) * (digitSlot.height * 0.38)
        scale: 0.86 + digitSlot._anim * 0.14
    }
}
