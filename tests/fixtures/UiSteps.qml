// Runs named steps in order for the offscreen UI checks. A step returns false while it waits and throws to fail; a
// failure, or a step that never finishes, names itself. Clicks and keys are real input events, so focus, shortcuts and
// overlapping items are tested too. Depends on QtTest's TestEvent.
import QtQuick
import QtTest as QtTesting

Item {
    id: runner
    // Prefix of the PASS and FAIL lines the Python checks look for.
    property string check: "UI"
    // [["what the step proves", () => false | undefined], …]
    property var steps: []
    property int index: 0
    property int patience: 9000
    property double since: 0
    // Input events run the event loop, so the timer could start the next step inside the current one.
    property bool stepping: false
    // Things done once although their step is asked again while it waits.
    property var done: []
    // Where names are looked up unless a step says otherwise.
    property Item scope: null
    signal finished(bool passed)

    QtTesting.TestEvent { id: events }

    // ============================================================
    // Looking
    // ============================================================
    function matching(item, predicate, found) {
        const result = found ?? [];
        if (!item || !item.visible) return result;
        if (predicate(item)) result.push(item);
        for (const child of item.children ?? []) matching(child, predicate, result);
        // A clipping card hangs its content where `children` does not list it.
        if (item.clipContent === true) for (const child of item.content) if (child.visible !== undefined) matching(child, predicate, result);
        return result;
    }
    function all(name, within) { return matching(within ?? scope, item => item.objectName === name); }
    function named(name, within) { return all(name, within)[0] ?? null; }
    // Also finds hidden helpers, such as a file dialog's stand-in.
    function anywhere(item, predicate) {
        if (!item) return null;
        if (predicate(item)) return item;
        for (const child of item.children ?? []) { const found = anywhere(child, predicate); if (found) return found; }
        return null;
    }
    // Sheets are popups, not items: each hangs in the resources of the page or panel that owns it.
    function sheets(item, found) {
        const result = found ?? [];
        for (const child of item?.data ?? item?.resources ?? []) {
            if (typeof child?.dismiss === "function" && typeof child.opened === "boolean") result.push(child);
            else if (child?.children !== undefined && child !== item) sheets(child, result);
        }
        return result;
    }
    function texts(within) { return matching(within ?? scope, item => typeof item.text === "string" && item.text !== "").map(item => item.text); }
    function shows(text, within) { return texts(within).some(shown => shown.includes(text)); }
    function expect(value, message) { if (!value) throw new Error(message); }
    function equal(actual, wanted, message) {
        if (JSON.stringify(actual) !== JSON.stringify(wanted)) throw new Error(message + ": " + JSON.stringify(actual) + " instead of " + JSON.stringify(wanted));
    }
    // Visible words that stick out of a frame, which is how a broken narrow layout shows.
    function overflowing(frame) {
        return matching(frame, item => typeof item.contentWidth === "number" && item.text && item.width > 0).filter(item => {
            const left = item.mapToItem(frame, 0, 0).x;
            return left < -1 || left + Math.min(item.width, item.contentWidth) > frame.width + 1;
        }).map(item => item.text);
    }

    // Words shortened to "…". Icons are text too, but their names never show.
    function cut(within) {
        return matching(within, item => item.truncated === true && item.text && !/Material/.test(item.font?.family ?? "")).map(item => item.text);
    }

    // ============================================================
    // Acting
    // ============================================================
    // Scrolls a page until an item below or above its window can be reached, as a person would.
    function reveal(item) {
        for (let above = item.parent; above; above = above.parent) {
            if (typeof above.contentY !== "number" || typeof above.contentHeight !== "number" || !above.contentItem) continue;
            const top = item.mapToItem(above.contentItem, 0, 0).y, bottom = top + item.height;
            if (top < above.contentY || bottom > above.contentY + above.height)
                above.contentY = Math.max(0, Math.min(above.contentHeight - above.height, top - above.height / 2));
        }
    }
    function click(target) {
        const item = typeof target === "string" ? named(target) : target;
        if (!item) throw new Error("Nothing to click: " + target);
        if (!item.enabled) throw new Error("Disabled: " + (item.objectName || item));
        // Rows move on the next frame after a change; the click must land where they will be.
        for (let above = item.parent; above; above = above.parent) if (typeof above.forceLayout === "function") above.forceLayout();
        reveal(item);
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
    }
    function hover(item, x, y) { events.mouseMove(item, x, y, 0, Qt.NoButton, Qt.NoModifier); }
    // Runs an action the first time only; true when it ran.
    function once(key, action) {
        if (done.includes(key)) return false;
        done = done.concat(key);
        action();
        return true;
    }
    function press(key, modifiers) { events.keyClick(key, modifiers ?? Qt.NoModifier, 0); }
    function type(field, text) {
        field.forceActiveFocus();
        for (const letter of text) events.keyClickChar(letter, Qt.NoModifier, 0);
    }
    // The menu of a FilterMenu or SelectField is a separate popup window offscreen, so its choice is made directly.
    function choose(name, value) {
        const menus = [];
        const search = item => {
            if (item?.objectName === name && typeof item.openDropdownMenu === "function") menus.push(item);
            for (const child of item?.children ?? []) search(child);
        };
        search(scope);
        if (!menus.length) throw new Error("No menu " + name);
        if (!menus[0].optionValues.includes(value)) throw new Error("Menu " + name + " does not offer " + value + ": " + menus[0].optionValues);
        menus[0].valueChanged(value);
    }

    Timer {
        interval: 60
        repeat: true
        running: runner.steps.length > 0
        onTriggered: {
            if (runner.stepping) return;
            if (runner.index >= runner.steps.length) { stop(); console.warn(runner.check + "_PASS " + runner.steps.length + " steps"); runner.finished(true); return; }
            const [title, step] = runner.steps[runner.index];
            if (runner.since === 0) runner.since = Date.now();
            runner.stepping = true;
            try {
                if (step() === false) {
                    if (Date.now() - runner.since < runner.patience) return;
                    throw new Error("still waiting after " + runner.patience + " ms");
                }
                runner.index++;
                runner.since = 0;
            } catch (error) {
                stop();
                console.error(runner.check + "_FAIL step " + (runner.index + 1) + ", " + title + ": " + error.message + "\n" + (error.stack ?? ""));
                runner.finished(false);
            } finally {
                runner.stepping = false;
            }
        }
    }
}
