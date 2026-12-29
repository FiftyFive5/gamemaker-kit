// =====================================================================
// Hordes: hundreds of agents that share one path field and push each other apart.
// Agents are structs, not instances. Coordinates are relative to the top left of the grid.
//
//   horde = horde_create(64, 48, 32);                    // columns, rows, cell size
//   horde_set_cost(horde, 10, 5, 0);                     // 0 = wall, 1 = normal, higher = avoided
//   horde_set_wall(horde, 12, 5, 80);                   // breakable wall; agents that reach it get agent.wall = cell
//   horde_set_goals(horde, [[32, 0]]);                   // cells everyone walks to
//   horde_add(horde, x, y, 10, 60);                      // radius, speed in pixels per second
//   horde_step(horde, 1 / 60);                           // in Step, fixed time step
//   array_foreach(horde.agents, function(a) { draw_sprite(spr_enemy, 0, a.x, a.y); });   // in Draw
// =====================================================================

#macro HORDE_FAR 999999
#macro HORDE_RING 1024           // must be larger than the highest cell cost
#macro HORDE_THINK 3             // separation is recalculated every 3rd step per agent
#macro HORDE_NEIGHBOURS 16       // most neighbours looked at per agent

/// Keep the cell at least as large as the biggest agent's diameter
function horde_create(_cols, _rows, _cell) {
    var n = _cols * _rows;
    return {
        cols: _cols, rows: _rows, cell: _cell, agents: [], goals: [], step: 0,
        cost: array_create(n, 1), dist: array_create(n, HORDE_FAR), next: array_create(n, -2),
        walls: array_create(n, false), dirty: true, rebuild_in: 0, head: array_create(n, -1), used: [],
    };
}

function horde_set_cost(_h, _cx, _cy, _cost) {
    if (_cx < 0 || _cy < 0 || _cx >= _h.cols || _cy >= _h.rows) return;
    var c = _cy * _h.cols + _cx;
    _h.cost[c] = clamp(floor(_cost), 0, HORDE_RING - 1);
    _h.walls[c] = false;
    _h.dirty = true;
}

/// A wall that can be broken. The higher the cost, the further agents walk to avoid it.
/// Damage it from every agent whose .wall is this cell; when it falls, call horde_set_cost with the ground's cost.
function horde_set_wall(_h, _cx, _cy, _cost) {
    if (_cx < 0 || _cy < 0 || _cx >= _h.cols || _cy >= _h.rows) return;
    horde_set_cost(_h, _cx, _cy, max(1, _cost));
    _h.walls[_cy * _h.cols + _cx] = true;
}

/// _cells: [[cx, cy], ...]
function horde_set_goals(_h, _cells) { _h.goals = _cells; _h.dirty = true; }

function horde_add(_h, _x, _y, _radius, _speed) {
    var a = { x: _x, y: _y, r: _radius, spd: _speed, dir: 0, push_x: 0, push_y: 0, arrived: false, wall: -1 };
    array_push(_h.agents, a);
    return a;
}

function horde_cell(_h, _x, _y) {
    return clamp(floor(_y / _h.cell), 0, _h.rows - 1) * _h.cols + clamp(floor(_x / _h.cell), 0, _h.cols - 1);
}

/// Distance from every cell to the nearest goal: Dijkstra with a ring of buckets instead of a priority queue
function horde_rebuild(_h) {
    var W = _h.cols, H = _h.rows, n = W * H, cost = _h.cost, dist = array_create(n, HORDE_FAR);
    var ring = array_create(HORDE_RING), left = 0, cur = 0;
    for (var b = 0; b < HORDE_RING; b++) ring[b] = [];
    for (var g = 0; g < array_length(_h.goals); g++) {
        var gc = _h.goals[g][1] * W + _h.goals[g][0];
        if (cost[gc] == 0 || dist[gc] == 0) continue;
        dist[gc] = 0; array_push(ring[0], gc); left++;
    }
    while (left > 0) {
        var bucket = ring[cur mod HORDE_RING];
        if (array_length(bucket) == 0) { cur++; continue; }
        var c = array_pop(bucket); left--;
        if (dist[c] != cur) continue;                    // an outdated entry, a shorter way was found
        var cx = c mod W, cy = c div W, nc, nd;
        if (cx < W - 1) { nc = c + 1; nd = cur + cost[nc]; if (cost[nc] != 0 && nd < dist[nc]) { dist[nc] = nd; array_push(ring[nd mod HORDE_RING], nc); left++; } }
        if (cx > 0)     { nc = c - 1; nd = cur + cost[nc]; if (cost[nc] != 0 && nd < dist[nc]) { dist[nc] = nd; array_push(ring[nd mod HORDE_RING], nc); left++; } }
        if (cy < H - 1) { nc = c + W; nd = cur + cost[nc]; if (cost[nc] != 0 && nd < dist[nc]) { dist[nc] = nd; array_push(ring[nd mod HORDE_RING], nc); left++; } }
        if (cy > 0)     { nc = c - W; nd = cur + cost[nc]; if (cost[nc] != 0 && nd < dist[nc]) { dist[nc] = nd; array_push(ring[nd mod HORDE_RING], nc); left++; } }
    }
    _h.dist = dist;
    _h.next = array_create(n, -2);                       // -2 = not looked up yet
    _h.dirty = false;
}

/// Neighbour cell closest to a goal, or -1 when there is none (at the goal, or cut off)
function horde_next(_h, _c) {
    var known = _h.next[_c];
    if (known != -2) return known;
    var W = _h.cols, cost = _h.cost, walls = _h.walls, dist = _h.dist, cx = _c mod W, cy = _c div W, best = dist[_c], pick = -1;
    for (var oy = -1; oy <= 1; oy++) for (var ox = -1; ox <= 1; ox++) {
        var nx = cx + ox, ny = cy + oy;
        if ((ox == 0 && oy == 0) || nx < 0 || ny < 0 || nx >= W || ny >= _h.rows) continue;
        var nc = ny * W + nx;
        if (cost[nc] == 0) continue;
        if (ox != 0 && oy != 0) {                        // no corner cutting, walls are only attacked head-on
            var s1 = cy * W + nx, s2 = ny * W + cx;
            if (cost[s1] == 0 || cost[s2] == 0 || walls[s1] || walls[s2] || walls[nc]) continue;
        }
        if (dist[nc] < best) { best = dist[nc]; pick = nc; }
    }
    _h.next[_c] = pick;
    return pick;
}

/// Move everyone. _dt in seconds; pass the same value every step so results do not depend on the frame rate.
function horde_step(_h, _dt) {
    _h.rebuild_in -= _dt;
    if (_h.dirty && _h.rebuild_in <= 0) { horde_rebuild(_h); _h.rebuild_in = 0.5; }   // many walls can change at once
    _h.step++;
    var A = _h.agents, n = array_length(A), W = _h.cols, H = _h.rows, S = _h.cell, cost = _h.cost, walls = _h.walls, dist = _h.dist;
    if (n == 0) return;

    // linked list per cell in flat arrays: cheaper than reading structs in the inner loop
    var head = _h.head, used = _h.used;
    for (var i = 0; i < array_length(used); i++) head[used[i]] = -1;
    used = array_create(n); _h.used = used;
    var link = array_create(n, -1), PX = array_create(n), PY = array_create(n), PR = array_create(n);
    for (var i = 0; i < n; i++) {
        var a = A[i], c = horde_cell(_h, a.x, a.y);
        PX[i] = a.x; PY[i] = a.y; PR[i] = a.r;
        link[i] = head[c]; head[c] = i; used[i] = c;
    }

    for (var i = 0; i < n; i++) {
        var a = A[i], ax = a.x, ay = a.y, c = horde_cell(_h, ax, ay), cx = c mod W, cy = c div W;
        a.arrived = (dist[c] == 0);
        a.wall = -1;

        // 1) push away from neighbours; recalculated in turns, the last result is used in between
        if (((i + _h.step) mod HORDE_THINK) == 0) {
            var sx = 0, sy = 0, seen = 0, ar = a.r;
            for (var oy = max(0, cy - 1); oy <= min(H - 1, cy + 1); oy++) for (var ox = max(0, cx - 1); ox <= min(W - 1, cx + 1); ox++) {
                var j = head[oy * W + ox];
                while (j >= 0 && seen < HORDE_NEIGHBOURS) {
                    if (j != i) {
                        var dx = ax - PX[j], dy = ay - PY[j], rr = ar + PR[j];
                        if (abs(dx) < rr && abs(dy) < rr) {
                            var dd = dx * dx + dy * dy;
                            if (dd < 0.01) { dx = lengthdir_x(1, i * 137); dy = lengthdir_y(1, i * 137); dd = 1; }   // exactly on top of each other
                            if (dd < rr * rr) { var d = sqrt(dd); sx += dx / d * (rr - d); sy += dy / d * (rr - d); }
                        }
                        seen++;
                    }
                    j = link[j];
                }
            }
            a.push_x = sx * 0.3; a.push_y = sy * 0.3;
        }

        // 2) walk to the next cell of the field
        var mx = 0, my = 0, to = horde_next(_h, c);
        if (cost[c] == 0) {                              // pushed into a wall: leave by the best open neighbour
            var far = infinity;
            for (var oy = max(0, cy - 1); oy <= min(H - 1, cy + 1); oy++) for (var ox = max(0, cx - 1); ox <= min(W - 1, cx + 1); ox++) {
                var o = oy * W + ox;
                if (cost[o] != 0 && dist[o] < far) { far = dist[o]; to = o; }
            }
        }
        if (to >= 0) {
            a.dir = point_direction(ax, ay, (to mod W + 0.5) * S, (to div W + 0.5) * S);
            if (walls[to] && to != c) a.wall = to;               // stand still and attack
            else { mx = lengthdir_x(a.spd * _dt, a.dir); my = lengthdir_y(a.spd * _dt, a.dir); }
        }

        // 3) never let the crowd push someone into a wall: drop the push first, then the move
        var nx = clamp(ax + mx + a.push_x, 0, W * S - 1), ny = clamp(ay + my + a.push_y, 0, H * S - 1);
        var nc = horde_cell(_h, nx, ny);
        if (nc != c && (cost[nc] == 0 || walls[nc])) {
            nx = clamp(ax + mx, 0, W * S - 1); ny = clamp(ay + my, 0, H * S - 1);
            nc = horde_cell(_h, nx, ny);
            if (nc != c && (cost[nc] == 0 || walls[nc])) { nx = ax; ny = ay; }
        }
        a.x = nx; a.y = ny; PX[i] = nx; PY[i] = ny;
    }
}
