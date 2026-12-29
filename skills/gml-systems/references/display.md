# Display recipes: window, fullscreen, sprite fonts

## Fullscreen that does not crash

Exclusive fullscreen can fail on some Windows PCs with a swap chain "access denied" error. A borderless window
looks the same, and alt-tabs without trouble:

```gml
function screen_apply(_fullscreen, _w = 1280, _h = 720) {
    window_enable_borderless_fullscreen(true);     // before switching
    window_set_fullscreen(_fullscreen);
    if (!_fullscreen) {
        // leave room for the title bar and taskbar, or Windows cuts the window off
        var s = min(1, display_get_width() * 0.95 / _w, display_get_height() * 0.88 / _h);
        window_set_size(floor(_w * s), floor(_h * s));
        call_later(2, time_source_units_frames, function() { window_center(); });   // the size applies a frame later
    }
}
```

The window size also changes late, or because the player drags the border. Check it every step, not only after
your own call:

```gml
// controller, Step
var w = window_get_width(), h = window_get_height();
if (w > 0 && h > 0 && (w != surface_get_width(application_surface) || h != surface_get_height(application_surface))) {
    surface_resize(application_surface, w, h);     // both are 0 while minimised
}
```

Keep the GUI at a fixed base size with `display_set_gui_maximise` or `display_set_gui_size`, and test 16:10, 21:9
and a small laptop, not only 16:9.

## Sprite fonts with Turkish (and other) letters

```gml
// one frame per character, in exactly this order
global.font_map = " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.,!?:;'\"-+()/%ÇçĞğİıÖöŞşÜü";
global.fnt = font_add_sprite_ext(spr_font, global.font_map, true, 1);
```

- The number of frames must equal the number of characters. One missing frame shifts every later letter:
  `if (sprite_get_number(spr_font) != string_length(global.font_map)) show_debug_message("font map mismatch");`
- Characters that are not in the map are not drawn, without any error. Check translations against it:

```gml
function font_missing(_text, _map) {
    var out = "";
    for (var i = 1; i <= string_length(_text); i++) {
        var c = string_char_at(_text, i);
        if (c != "\n" && string_pos(c, _map) == 0 && string_pos(c, out) == 0) out += c;
    }
    return out;
}
```

- Draw Ğ Ş İ from G S I by adding the mark. Leave space above capitals in **every** frame, or the dot of İ is cut
  off. `ı` has no dot and is a different character from `i`.
- `string_upper` and `string_lower` do not know Turkish: i becomes I, not İ. Write headings in the case you want.
- Draw pixel fonts at whole-number scales and whole-number positions.
- Save `.gml` and language files as UTF-8. `ÅŸ` in the game where `ş` should be means a tool read the file with the
  wrong encoding. Fix the file, not the font.
