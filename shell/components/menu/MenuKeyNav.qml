import QtQuick

// Keyboard navigation for a DeloWay context menu: Up/Down move a highlight over the
// menu's MenuItem rows (in their visual order, skipping hidden and disabled ones, wrapping
// at the ends), Home/End jump, Enter/Space trigger. Give it the item that holds the rows:
//   MenuKeyNav { id: nav; rows: menuCol }   …   Keys.onPressed: e => nav.handle(e)
QtObject {
    id: nav

    property Item rows: null
    property int index: -1

    function items() {
        const out = [];
        const walk = it => {
            for (let i = 0; i < it.children.length; i++) {
                const c = it.children[i];
                if (!c.visible) continue;
                if (c.objectName === "deloMenuItem") {
                    if (c.enabled) out.push(c);
                } else {
                    walk(c);
                }
            }
        };
        if (nav.rows) walk(nav.rows);
        return out;
    }

    function select(i) {
        const list = items();
        for (let k = 0; k < list.length; k++) list[k].keyCurrent = (k === i);
        nav.index = list.length ? i : -1;
    }

    function move(step) {
        const n = items().length;
        if (!n) return;
        select(nav.index < 0 ? (step > 0 ? 0 : n - 1) : (nav.index + step + n) % n);
    }

    function reset() {
        const list = items();
        for (let k = 0; k < list.length; k++) list[k].keyCurrent = false;
        nav.index = -1;
    }

    // Returns true when the key was a navigation key.
    function handle(event) {
        switch (event.key) {
        case Qt.Key_Down: move(1); break;
        case Qt.Key_Up: move(-1); break;
        case Qt.Key_Home: select(0); break;
        case Qt.Key_End: select(items().length - 1); break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: {
            const list = items();
            if (nav.index >= 0 && nav.index < list.length) list[nav.index].triggered();
            break;
        }
        default: return false;
        }
        event.accepted = true;
        return true;
    }
}
