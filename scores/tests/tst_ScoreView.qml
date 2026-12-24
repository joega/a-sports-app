import QtQuick
import QtTest
import "../../ui" as Ui

TestCase {
    id: test
    name: "ScoreView"
    when: windowShown
    visible: true
    width: 1400
    height: 500

    Component {
        id: scores
        Ui.ScoreView {
            id: view
            width: 862 // 760 px main window at its minimum scale, minus gutters
            height: 290
            model: 31
            delegate: Item {
                width: view.cellWidth - 12
                height: view.cellHeight - (view.gridMode ? 12 : 0)
                function focusKey() { forceActiveFocus(Qt.TabFocusReason); }
            }
        }
    }

    function test_reflow() {
        const view = createTemporaryObject(scores, test);
        compare(view.columns, 1);
        compare(view.cellHeight, 82);
        view.focusRow(20);
        tryVerify(() => view.currentItem.activeFocus);
        view.gridMode = true;
        compare(view.columns, 2);
        compare(view.pageStep, 2);
        tryVerify(() => view.currentItem.y >= view.contentY
            && view.currentItem.y + view.currentItem.height <= view.contentY + view.height);
        view.width = 1300;
        compare(view.columns, 3);
        tryVerify(() => view.currentItem.y >= view.contentY
            && view.currentItem.y + view.currentItem.height <= view.contentY + view.height);
        compare(view.currentIndex, 20);
        view.focusRow(33);
        compare(view.currentIndex, 30);
        view.gridMode = false;
        compare(view.columns, 1);
        compare(view.currentIndex, 30);
        view.focusRow(-1);
        compare(view.currentIndex, 0);
    }

    function test_density() {
        const view = createTemporaryObject(scores, test, {gridMode: true, width: 868});
        compare(view.columns, 2);
        const standard = view.cellHeight;
        view.density = "compact";
        verify(view.cellHeight < standard);
        view.density = "comfortable";
        verify(view.cellHeight > standard);
        view.width = 700;
        compare(view.columns, 1);
        view.model = 0;
        view.focusRow(0);
        compare(view.currentIndex, -1);
    }
}
