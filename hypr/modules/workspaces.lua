-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/ for more

-- Move kitty to 100 100 and add an anim style
hl.window_rule({
    name = "move-kitty",
    match = { class = "kitty" },

    move = "100 100",
    animation = "popin",
})

-- Disable blur for firefox
hl.window_rule({
    name = "no-blur-firefox",
    match = { class = "firefox" },

    no_blur = true,
})

-- Move kitty to the center of the cursor
hl.window_rule({
    name = "center-kitty-on-cursor",
    match = { class = "kitty" },

    move = "(cursor_x-(window_w*0.5)) (cursor_y-(window_h*0.5))",
})

-- Fix pinentry losing focus
-- NOTE: `stay_focused` wasn't confirmed against the full wiki effects list;
-- ported verbatim, needs a live hyprctl reload to double check.
hl.window_rule({
    name = "pinentry-stay-focused",
    match = { class = "(pinentry-)(.*)" },

    stay_focused = true,
})

-- Blur behind the quickshell bar and frame, for its translucent glass mode.
-- That layer spans the whole screen so it can draw the frame, and its middle is
-- fully transparent: without ignore_alpha the blur would cover the entire
-- desktop. 0.5 sits below the glass frame's 0.75 alpha and above antialiased
-- edges. The anchored namespace keeps the border-exclusion layers out.
-- xray is deliberately unset: it would blur only the wallpaper, which is
-- cheaper, but popouts would then show wallpaper instead of the windows behind
-- them.
hl.layer_rule({
    name = "blur-quickshell-shell",
    match = { namespace = "^quickshell-jose:shell$" },

    blur = true,
    ignore_alpha = 0.5,
})
