import QtQuick
import QtTest
import "../../modules/launcher"

// The launcher's list with real wheel and pointer events: rows of 50 px, 7 in view, 60 rows
Item {
    id: host

    width: 400
    height: 350

    ScrollingList {
        id: list

        anchors.fill: parent
        rowHeight: 50
        // Fixed step and no build-up, so the distances below are exact (test_fastSpinBuildsUp turns it on)
        wheelStep: 87.5
        wheelAcceleration: 1
        model: 60
        delegate: Rectangle {
            required property int index

            width: ListView.view?.width ?? 0
            height: 50
            color: index % 2 ? "white" : "lightgrey"
        }
    }

    SignalSpy {
        id: clicks

        target: list
        signalName: "rowClicked"
    }

    TestCase {
        name: "ScrollingList"
        when: windowShown

        function init(): void {
            list.wheelAcceleration = 1;
            list.reset();
            clicks.clear();
            // Start each test with the pointer outside the list
            mouseMove(host, 399, 349);
            list.pointerActive = false;
            list.reset();
        }

        function settle(): void {
            tryVerify(() => !list.scrolling, 2000);
        }

        function test_wheelNotchScrollsAStep(): void {
            mouseWheel(list, 200, 100, 0, -120);
            settle();
            compare(list.contentY, 87.5);
        }

        function test_wheelMovesOnTheFirstFrame(): void {
            mouseWheel(list, 200, 100, 0, -120);
            wait(40);
            verify(list.contentY > 10, `after 40 ms the list had only moved ${list.contentY} px`);
            verify(list.contentY < 87.5);
        }

        function test_fastNotchesAddUp(): void {
            for (let i = 0; i < 4; i++)
                mouseWheel(list, 200, 100, 0, -120);
            settle();
            compare(list.contentY, 350);
        }

        function test_fastSpinBuildsUp(): void {
            list.wheelAcceleration = 1.25;
            for (let i = 0; i < 4; i++)
                mouseWheel(list, 200, 100, 0, -120);
            settle();
            // 87.5 × (1 + 1.25 + 1.5625 + 1.953125)
            fuzzyCompare(list.contentY, 87.5 * 5.765625, 0.5);
            // A notch after a pause moves the plain step again
            wait(200);
            const before = list.contentY;
            mouseWheel(list, 200, 100, 0, -120);
            settle();
            fuzzyCompare(list.contentY - before, 87.5, 0.5);
        }

        function test_pressReportsTheRowAndWhere(): void {
            const presses = [];
            const watch = (index, x, y) => presses.push([index, x, y]);
            list.rowPressed.connect(watch);
            mousePress(list, 120, 130, Qt.LeftButton);
            compare(list.pressedIndex, 2);
            mouseRelease(list, 120, 130, Qt.LeftButton);
            compare(list.pressedIndex, -1);
            list.rowPressed.disconnect(watch);
            compare(presses.length, 1);
            compare(presses[0][0], 2);
            compare(presses[0][1], 120);
            compare(presses[0][2], 30);
        }

        function test_turningBackReactsAtOnce(): void {
            for (let i = 0; i < 4; i++)
                mouseWheel(list, 200, 100, 0, -120);
            wait(30);
            const before = list.contentY;
            mouseWheel(list, 200, 100, 0, 120);
            mouseWheel(list, 200, 100, 0, 120);
            wait(50);
            const peak = list.contentY;
            settle();
            compare(list.contentY, 175);
            verify(peak - before < 150, "the list kept running on after turning back");
        }

        function test_stopsAtTheEnds(): void {
            mouseWheel(list, 200, 100, 0, 120);
            settle();
            compare(list.contentY, list.minY);
            for (let i = 0; i < 40; i++)
                mouseWheel(list, 200, 100, 0, -120);
            settle();
            compare(list.contentY, list.maxY);
            compare(list.maxY, 60 * 50 - 350);
        }

        // The case from the report: the pointer stays still over the list and the wheel turns
        function test_selectionStaysStillWhileScrolling(): void {
            mouseMove(list, 200, 125); // row 2
            compare(list.currentIndex, 2);
            const seen = [];
            const watch = () => seen.push(list.currentIndex);
            list.currentIndexChanged.connect(watch);
            for (let i = 0; i < 3; i++) {
                mouseWheel(list, 200, 125, 0, -120);
                wait(30);
            }
            verify(list.scrolling);
            compare(list.currentIndex, 2, "the selection moved while the list was scrolling");
            settle();
            list.currentIndexChanged.disconnect(watch);
            // Once stopped, the row under the pointer: (125 + 262.5) / 50
            compare(list.currentIndex, 7);
            compare(seen.length, 1, `the selection changed ${seen.length} times: ${seen}`);
        }

        function test_pointerMovePicksTheRowUnderIt(): void {
            mouseMove(list, 200, 10);
            compare(list.currentIndex, 0);
            mouseMove(list, 200, 160);
            compare(list.currentIndex, 3);
            mouseMove(list, 200, 340);
            compare(list.currentIndex, 6);
        }

        function test_keyboardTakesTheSelectionBack(): void {
            mouseMove(list, 200, 125);
            compare(list.currentIndex, 2);
            for (let i = 0; i < 8; i++)
                list.moveSelection(true);
            compare(list.currentIndex, 10);
            verify(!list.pointerActive);
            settle();
            // Row 10 brought into view at the bottom, and the still pointer does not take it
            compare(list.contentY, 11 * 50 - 350);
            compare(list.currentIndex, 10);
        }

        function test_clickReportsTheRow(): void {
            mouseWheel(list, 200, 100, 0, -240);
            settle();
            mouseClick(list, 200, 30, Qt.LeftButton);
            compare(clicks.count, 1);
            // (30 + 175) / 50
            compare(clicks.signalArguments[0][0], 4);
            compare(clicks.signalArguments[0][1], Qt.LeftButton);
            mouseClick(list, 200, 30, Qt.RightButton);
            compare(clicks.signalArguments[1][1], Qt.RightButton);
        }

        function test_newResultsGoBackToTheTop(): void {
            mouseWheel(list, 200, 100, 0, -600);
            settle();
            verify(list.contentY > 0);
            list.model = 12;
            list.reset();
            compare(list.contentY, list.minY);
            compare(list.currentIndex, 0);
            list.model = 60;
            list.reset();
        }
    }
}
