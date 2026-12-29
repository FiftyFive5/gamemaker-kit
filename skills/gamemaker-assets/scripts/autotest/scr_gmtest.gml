// =====================================================================
// gamemaker-kit autotest module. gm.py test adds this to a COPY of the project;
// it never becomes part of your real game.
//
// A scenario is a list of steps queued by a function:
//
//   gmtest_scenario("smoke", function() {
//       gmtest_wait(60);
//       gmtest_shot("title");
//       gmtest_do(function() { room_goto(rm_game); });
//       gmtest_until(function() { return instance_exists(obj_player); }, 120, "player appears");
//       gmtest_hold(vk_right, 30);
//       gmtest_check(function() { return obj_player.x > 100; }, "player walked right");
//       gmtest_shot("walked");
//   });
// =====================================================================

/// Shared state (created on first use, because script load order is not guaranteed)
function __gmtest() {
    static S = {
        scenarios: {}, steps: [], i: 0, wait: 0, left: 0, held: -1, frame: 0, shots: 0,
        checks: 0, fails: 0, name: "", running: false, finished: false, fps_log: -1,
    };
    return S;
}

// ---------------------------------------------------------------- writing scenarios

/// @param {String}   _name
/// @param {Function} _fn     queues the steps
function gmtest_scenario(_name, _fn) { __gmtest().scenarios[$ _name] = _fn; }

function __gmtest_push(_step) { array_push(__gmtest().steps, _step); }

/// Do nothing for this many frames
function gmtest_wait(_frames) { __gmtest_push({ kind: "wait", frames: _frames }); }
/// Run any code once. It is not bound to an instance: use with (obj_x) { } or obj_x.variable inside.
function gmtest_do(_fn, _label = "do") { __gmtest_push({ kind: "do", fn: _fn, label: _label }); }
/// Wait until the function returns true; fails after _timeout frames
function gmtest_until(_fn, _timeout, _label) { __gmtest_push({ kind: "until", fn: _fn, timeout: _timeout, label: _label }); }
/// Passes when the function returns true; a failed check does not stop the scenario
function gmtest_check(_fn, _label) { __gmtest_push({ kind: "check", fn: _fn, label: _label }); }
/// Save the screen as NN_name.png
function gmtest_shot(_name) { __gmtest_push({ kind: "shot", label: _name }); }
/// Hold a keyboard key (vk_right, ord("W")...) for this many frames
function gmtest_hold(_key, _frames) { __gmtest_push({ kind: "hold", key: _key, frames: max(1, _frames) }); }
/// Press a key for one frame
function gmtest_tap(_key) { gmtest_hold(_key, 1); }
/// Measure fps_real between start and stop; written to the log as average, worst 1% and minimum
function gmtest_fps_start() { __gmtest_push({ kind: "fps_start" }); }
function gmtest_fps_stop(_label) { __gmtest_push({ kind: "fps_stop", label: _label }); }
/// Write a line to the test log right now (call it inside gmtest_do)
function gmtest_log(_text) {
    var f = file_text_open_append("gmtest_log.txt");
    file_text_write_string(f, string(__gmtest().frame) + " " + string(_text));
    file_text_writeln(f);
    file_text_close(f);
}

// ---------------------------------------------------------------- running

function __gmtest_fail(_text) { __gmtest().fails++; gmtest_log("FAIL " + _text); }

function __gmtest_finish(_reason) {
    var S = __gmtest();
    if (S.finished) return;
    S.finished = true;
    if (S.held != -1) keyboard_key_release(S.held);
    gmtest_log("END " + _reason);
    var f = file_text_open_write("gmtest_done.txt");
    file_text_write_string(f, json_stringify({
        scenario: S.name, reason: _reason, passed: (_reason == "finished" && S.fails == 0),
        checks: S.checks, fails: S.fails, frames: S.frame, shots: S.shots,
    }));
    file_text_close(f);
}

/// Runs once, on the first frame
function __gmtest_boot() {
    var S = __gmtest();
    // Safety: only ever play inside the runner's own save area, never next to a real save file
    if (string_pos("gmtest", game_save_id) == 0 || !file_exists("gmtest_run.txt")) {
        show_debug_message("gmtest: not started by the test runner, closing. Save area: " + game_save_id);
        game_end();
        return;
    }
    exception_unhandled_handler(function(_e) {
        __gmtest_fail("CRASH " + string(_e.longMessage));
        __gmtest_finish("crashed");
        return 1;
    });
    var f = file_text_open_read("gmtest_run.txt");
    S.name = file_text_read_string(f);
    file_text_close(f);
    audio_master_gain(0);
    if (window_get_fullscreen()) window_set_fullscreen(false);
    gmtest_log("START " + S.name + " save area " + game_save_id);
    if (!variable_struct_exists(S.scenarios, S.name)) {
        __gmtest_fail("no scenario named " + S.name + " (have: " + string(variable_struct_get_names(S.scenarios)) + ")");
        __gmtest_finish("missing scenario");
        game_end();
        return;
    }
    var fn = S.scenarios[$ S.name];
    fn();
    S.running = true;
    call_later(1, time_source_units_frames, __gmtest_tick, true);
}

function __gmtest_tick() {
    var S = __gmtest();
    if (!S.running) return;
    S.frame++;
    if ((S.frame mod 60) == 0) {   // the runner's watchdog looks at this file
        var h = file_text_open_write("gmtest_alive.txt");
        file_text_write_string(h, string(S.frame));
        file_text_close(h);
    }
    if (is_array(S.fps_log)) array_push(S.fps_log, fps_real);
    if (S.wait > 0) { S.wait--; return; }
    if (S.held != -1) { keyboard_key_release(S.held); S.held = -1; }
    if (S.i >= array_length(S.steps)) {
        S.running = false;
        __gmtest_finish("finished");
        game_end();
        return;
    }
    var st = S.steps[S.i], next = true;
    try {
        switch (st.kind) {
            case "wait": S.wait = st.frames - 1; break;
            case "do": gmtest_log("do " + st.label); st.fn(); break;
            case "check":
                S.checks++;
                if (st.fn()) gmtest_log("ok " + st.label); else __gmtest_fail(st.label);
                break;
            case "until":
                if (st.fn()) { S.checks++; S.left = 0; gmtest_log("ok " + st.label); }
                else if (++S.left > st.timeout) { S.checks++; S.left = 0; __gmtest_fail(st.label + " (timed out after " + string(st.timeout) + " frames)"); }
                else next = false;
                break;
            case "shot":
                S.shots++;
                var n = string_replace_all(string_format(S.shots, 2, 0), " ", "0") + "_" + st.label + ".png";
                screen_save("gmtest_" + n);
                gmtest_log("shot " + n);
                break;
            case "hold": keyboard_key_press(st.key); S.held = st.key; S.wait = st.frames - 1; break;
            case "fps_start": S.fps_log = []; break;
            case "fps_stop":
                var L = S.fps_log, c = is_array(L) ? array_length(L) : 0, sum = 0;
                S.fps_log = -1;
                if (c == 0) { gmtest_log("fps " + st.label + ": no samples"); break; }
                for (var q = 0; q < c; q++) sum += L[q];
                array_sort(L, true);
                gmtest_log("fps " + st.label + ": avg " + string(round(sum / c)) + ", worst 1% " + string(round(L[floor(c * 0.01)]))
                    + ", min " + string(round(L[0])) + " (fps_real, " + string(c) + " frames)");
                break;
        }
    } catch (_e) {
        __gmtest_fail(st.kind + " step " + string(S.i) + ": " + string(_e.longMessage));
        S.left = 0;
    }
    if (next) S.i++;
}

call_later(1, time_source_units_frames, __gmtest_boot);
