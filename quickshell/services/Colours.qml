//
// The shell's colour API.
//
// Wraps the matugen-generated Scheme.qml and adds the bits the generated file
// can't know about: whether we're on a light or dark scheme, whether the glass
// look is on, and the M3 surface "layer" helper used to tint containers when it
// is.
//
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

Singleton {
    id: root

    // The committed scheme: matugen's generated Scheme.qml, which is an instance
    // of M3Palette so that `preview` below can be the same shape.
    readonly property M3Palette current: Scheme {}

    // Filled by load() from a `matugen --dry-run`, so the wallpaper picker can
    // retint the whole shell without writing a thing. Nothing else should touch it.
    readonly property M3Palette preview: M3Palette {}

    property bool showPreview: false

    readonly property M3Palette palette: showPreview ? preview : current
    readonly property TPalette tPalette: TPalette {}

    // What the shell is painted in - the preview while one is up.
    readonly property bool light: modeOf(palette)

    // What is actually on disk, preview or not. Theme reads this rather than
    // `light`: it drives `theme-mode apply`, which moves the portal key and the
    // GTK3 theme, and scrolling the picker past a light wallpaper in dark mode
    // would otherwise flip Firefox and every GTK3 app to match a preview that
    // was never committed. The failure is invisible from inside the shell.
    readonly property bool currentLight: modeOf(current)

    // Whether scripts/theme-mode's flag file asks for glass. Lives here rather
    // than in Appearance, which this file already imports: tokens depending on
    // a service would be circular. Theme also sets it, to move ahead of the
    // script.
    property bool glassWanted: false

    // Glass is a look *over* light mode, never a third palette, so a dark scheme
    // ignores the flag. currentLight for the same reason Theme reads it: a
    // wallpaper preview must not change what the shell is.
    readonly property bool glass: glassWanted && currentLight

    // What the frame and the notification drawer are painted in. A light
    // surface is all but white, which over a dark wallpaper turns to grey milk,
    // so glass takes the wallpaper's own accent instead.
    readonly property color sheet: glass ? palette.m3primaryFixedDim : palette.m3surface

    // The bright line along the frame's inner edge
    readonly property color glassEdge: glass ? Qt.rgba(1, 1, 1, Appearance.transparency.edge) : "transparent"

    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/theme-mode`

    // Anything but the two words is a write caught half way: the script writes
    // in place, so the file is briefly empty, and taking that for "off" would
    // blink the glass out. A missing file is onLoadFailed's job.
    function readGlass(): void {
        const value = glassFile.text().trim();
        if (value === "on" || value === "off")
            glassWanted = value === "on";
    }

    // Puts the flag back to what the file says, after a script run that may not
    // have done what was assumed of it. Waits for the read, and reads whether or
    // not the content changed: an optimistic value over an unchanged file is
    // exactly the case to correct.
    function reloadGlass(): void {
        glassFile.reload();
        glassFile.waitForJob();
        readGlass();
    }

    // Every matugen run reloads the config, so this has to be right on the first
    // frame or each theme change flashes opaque: hence the blocking read.
    Component.onCompleted: readGlass()

    FileView {
        id: glassFile

        path: `${root.stateDir}/glass`
        blockLoading: true
        // Not having been switched on yet is the normal state, not an error
        printErrors: false
        // Switched on once the directory is known to exist, below
        watchChanges: false

        onFileChanged: reload()
        onLoaded: root.readGlass()
        onLoadFailed: root.glassWanted = false
    }

    // FileView watches the file and its directory, so it sees the file being
    // created - but not if the directory is missing too, as it is until the
    // script first stores something. So make it, then start watching, and read
    // again for anything written in between.
    Process {
        running: true
        command: ["mkdir", "-p", root.stateDir]
        onRunningChanged: {
            if (running)
                return;

            glassFile.watchChanges = true;
            glassFile.reload();
        }
    }

    // The template records the mode it generated in. Fall back to inferring it
    // from the surface for a scheme written before it did - every scheme has a
    // surface far from mid-grey, so that stays unambiguous in practice.
    function modeOf(p: M3Palette): bool {
        return p.mode ? p.mode === "light" : getLuminance(p.m3surface) > 0.5;
    }

    // Fills `preview` from the JSON `matugen ... --dry-run -j hex` writes.
    //
    // Two traps live in that dump. Its colour entries are keyed `color`, not
    // `hex` - the `.default.hex` the templates use is the *template engine's*
    // spelling and reads as undefined here. And the roles are snake_case, so the
    // names have to be converted.
    //
    // Walks the JSON rather than the palette's own properties: a plain object
    // enumerates predictably, where relying on a QObject to list its QML-declared
    // properties would put the whole mapping on undefined behaviour. The dump
    // carries every role we declare plus source_color, which converts to a name
    // no property has and is skipped by the undefined check.
    function load(data: string): void {
        const scheme = JSON.parse(data);
        const colours = scheme.colors ?? {};

        for (const role in colours) {
            const prop = "m3" + role.replace(/_(.)/g, (_, c) => c.toUpperCase());
            // An undeclared role reads back undefined; a declared one is a colour
            if (preview[prop] === undefined)
                continue;

            const colour = colours[role]?.default?.color;
            if (colour)
                preview[prop] = colour;
        }

        preview.mode = scheme.mode ?? (scheme.is_dark_mode ? "dark" : "light");
    }

    function getLuminance(c: color): real {
        if (c.r === 0 && c.g === 0 && c.b === 0)
            return 0;
        return Math.sqrt(0.299 * c.r ** 2 + 0.587 * c.g ** 2 + 0.114 * c.b ** 2);
    }

    // Brightens (dark scheme) or darkens (light scheme) a colour so that a
    // container still reads as raised once the surface behind it goes translucent.
    function alterColour(c: color, a: real, depth: int): color {
        const luminance = getLuminance(c);
        if (luminance === 0)
            return Qt.rgba(c.r, c.g, c.b, a);

        const offset = (!light || depth === 1 ? 1 : -depth / 2) * (light ? 0.2 : 0.3) * (1 - Appearance.transparency.base);
        const scale = (luminance + offset) / luminance;

        return Qt.rgba(Math.min(1, c.r * scale), Math.min(1, c.g * scale), Math.min(1, c.b * scale), a);
    }

    function layer(c: color, depth: int): color {
        if (!glass)
            return c;
        return depth === 0 ? Qt.alpha(sheet, Appearance.transparency.base) : alterColour(tinted(c), Appearance.transparency.layers, depth);
    }

    // Leans a surface towards the wallpaper's accent, for glass
    function tinted(c: color): color {
        return Qt.tint(c, Qt.alpha(palette.m3primaryContainer, Appearance.transparency.tint));
    }

    // Resolves a colour written in the config: either a literal "#rrggbb", or
    // the name of a role on the palette. Naming a role is what lets a config
    // entry follow the theme - a literal is one mode's colour frozen in place,
    // and #ffffff is invisible the moment the surface goes light.
    function role(name: string): color {
        if (name.startsWith("#"))
            return name;
        // qmllint disable missing-property
        return palette[name] ?? palette.m3onSurface;
        // qmllint enable missing-property
    }

    // A readable foreground for an arbitrary background, keeping its hue.
    function on(c: color): color {
        if (c.hslLightness < 0.5)
            return Qt.hsla(c.hslHue, c.hslSaturation, 0.9, 1);
        return Qt.hsla(c.hslHue, c.hslSaturation, 0.1, 1);
    }

    // Transparency-aware variants of the surfaces widgets actually sit on.
    component TPalette: QtObject {
        readonly property color m3surface: root.layer(root.palette.m3surface, 0)
        readonly property color m3surfaceContainer: root.layer(root.palette.m3surfaceContainer, 1)
        readonly property color m3surfaceContainerHigh: root.layer(root.palette.m3surfaceContainerHigh, 2)
        readonly property color m3surfaceContainerHighest: root.layer(root.palette.m3surfaceContainerHighest, 3)
        // The popouts sit directly over other windows, where a layer's alpha
        // would leave them unreadable
        readonly property color m3popout: root.glass ? Qt.alpha(root.tinted(root.palette.m3surfaceContainer), Appearance.transparency.popout) : root.palette.m3surfaceContainer
    }
}
