// KWin script (generated per call): bring the window matching __KEY__ to the front.
const key = "__KEY__".toLowerCase();
for (const w of workspace.windowList()) {
    const id = [w.resourceClass, w.resourceName, w.desktopFileName || ""].join(" ").toLowerCase();
    if (key !== "" && id.indexOf(key) >= 0 && w.normalWindow) {
        if (w.minimized) w.minimized = false;
        workspace.activeWindow = w;
        break;
    }
}
