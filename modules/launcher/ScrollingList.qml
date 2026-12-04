import QtQuick

// The launcher's list: rows of one height, its own wheel scrolling and one selection shared by the pointer and the
// keyboard. Only QtQuick, so tests/qml can drive it with real wheel and pointer events.
//
// - The wheel moves a target a step per notch and the list follows it frame by frame: it moves on the first frame,
//   eases into place, and a new notch (also the other way) only moves the target. A touchpad moves 1:1.
//   (Flickable's own wheel built up speed like a fling that a turn the other way first had to wear off.)
// - The selection is the keyboard's until the pointer really moves over the list. While the list scrolls it stays on
//   its row and goes with it; when the list stops it moves to the row under the pointer, once.
// - One layer over the rows takes the wheel and the pointer, so no row has to report its own hover.
ListView {
    id: root

    required property real rowHeight
    property real wheelStep: rowHeight * 2
    // Notches closer than this in time build up speed: each moves the step times a factor that grows by
    // wheelAcceleration per notch, up to wheelMaxBoost (1 = no build-up)
    property int wheelStreakMs: 110
    property real wheelAcceleration: 1.2
    property real wheelMaxBoost: 3
    // Seconds for the follow to cover ~63 % of what is left (~95 % in three times that)
    property real glide: 0.03

    property real wheelBoost: 1
    property double lastWheel: 0

    property bool pointerActive
    // Off, the rows take the pointer themselves (a row with buttons of its own)
    property bool pointerEnabled: true
    readonly property bool scrolling: follower.running || settle.running
    readonly property alias pointerInside: pointer.containsMouse
    // The row a button is held on, and where in it (for a press effect)
    property int pressedIndex: -1
    property real scrollTarget

    readonly property real minY: originY
    readonly property real maxY: originY + Math.max(0, contentHeight - height)

    signal rowClicked(index: int, button: int)
    signal rowPressed(index: int, x: real, y: real)

    function clampY(y: real): real {
        return Math.max(minY, Math.min(maxY, y));
    }

    function scrollTo(y: real, smooth: bool): void {
        scrollTarget = clampY(y);
        if (!smooth || Math.abs(scrollTarget - contentY) < 0.5) {
            follower.stop();
            contentY = scrollTarget;
            return;
        }
        follower.start();
    }

    // Back to the top with the first row chosen, for a new list of results
    function reset(): void {
        follower.stop();
        settle.stop();
        contentY = minY;
        scrollTarget = minY;
        pointerActive = false;
        currentIndex = count > 0 ? 0 : -1;
    }

    function moveSelection(down: bool): void {
        pointerActive = false;
        if (down)
            incrementCurrentIndex();
        else
            decrementCurrentIndex();
    }

    function ensureVisible(index: int): void {
        if (index < 0)
            return;
        const top = originY + index * rowHeight;
        const base = follower.running ? scrollTarget : contentY;
        if (top < base)
            scrollTo(top, true);
        else if (top + rowHeight > base + height)
            scrollTo(top + rowHeight - height, true);
    }

    function rowAt(y: real): int {
        if (count === 0)
            return -1;
        const index = Math.floor((y + contentY - originY) / rowHeight);
        return index >= 0 && index < count ? index : -1;
    }

    function selectUnderPointer(): void {
        if (!pointerActive || !pointer.containsMouse || scrolling)
            return;
        const index = rowAt(pointer.mouseY);
        if (index >= 0)
            currentIndex = index;
    }

    interactive: false
    boundsBehavior: Flickable.StopAtBounds
    highlightFollowsCurrentItem: false
    // Rows are recycled instead of built as they scroll in
    reuseItems: true
    cacheBuffer: rowHeight * 6

    onCurrentIndexChanged: {
        if (!pointerActive)
            ensureVisible(currentIndex);
    }
    onScrollingChanged: {
        if (!scrolling)
            selectUnderPointer();
    }
    onCountChanged: {
        if (contentY > maxY)
            scrollTo(maxY, false);
    }

    FrameAnimation {
        id: follower

        running: false
        onTriggered: {
            const left = root.scrollTarget - root.contentY;
            if (Math.abs(left) < 0.5) {
                root.contentY = root.scrollTarget;
                stop();
                return;
            }
            root.contentY += left * (1 - Math.exp(-frameTime / root.glide));
        }
    }

    // A touchpad has no glide to wait for: the list counts as scrolling until its events pause
    Timer {
        id: settle

        interval: 120
    }

    MouseArea {
        id: pointer

        property real lastX: -1
        property real lastY: -1

        // Over the rows (not inside the moving content), above them
        parent: root
        anchors.fill: parent
        z: 1
        enabled: root.pointerEnabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.rowAt(mouseY) >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

        // Qt also sends hover moves while the rows slide under a still pointer: only a real move counts
        onPositionChanged: mouse => {
            if (Math.abs(mouse.x - lastX) < 1 && Math.abs(mouse.y - lastY) < 1)
                return;
            lastX = mouse.x;
            lastY = mouse.y;
            root.pointerActive = true;
            root.selectUnderPointer();
        }
        onExited: {
            lastX = -1;
            lastY = -1;
        }
        onPressed: mouse => {
            const index = root.rowAt(mouse.y);
            root.pressedIndex = index;
            if (index >= 0)
                root.rowPressed(index, mouse.x, mouse.y + root.contentY - root.originY - index * root.rowHeight);
        }
        onReleased: root.pressedIndex = -1
        onCanceled: root.pressedIndex = -1
        onClicked: mouse => {
            const index = root.rowAt(mouse.y);
            if (index < 0)
                return;
            root.pointerActive = true;
            root.currentIndex = index;
            root.rowClicked(index, mouse.button);
        }
        onWheel: wheel => {
            root.pointerActive = true;
            // A touchpad reports the phases of its gesture; a mouse wheel does not. (Hyprland also gives the wheel a
            // pixel delta, ~15 px a notch, so the pixel delta alone does not mean a touchpad.)
            const touchpad = wheel.phase !== Qt.NoScrollPhase && wheel.pixelDelta.y !== 0;
            if (touchpad) {
                settle.restart();
                root.scrollTo(root.contentY - wheel.pixelDelta.y, false);
            } else if (wheel.angleDelta.y !== 0) {
                // In notches: a high-resolution wheel sends fractions of one
                const notches = wheel.angleDelta.y / 120;
                const now = Date.now();
                const sameWay = !follower.running || Math.sign(notches) === -Math.sign(root.scrollTarget - root.contentY);
                const boost = now - root.lastWheel < root.wheelStreakMs && sameWay ? root.wheelBoost * Math.pow(root.wheelAcceleration, Math.abs(notches)) : 1;
                root.wheelBoost = Math.min(root.wheelMaxBoost, boost);
                root.lastWheel = now;
                const base = follower.running ? root.scrollTarget : root.contentY;
                root.scrollTo(base - notches * root.wheelStep * root.wheelBoost, true);
            }
            wheel.accepted = true;
        }
    }
}
