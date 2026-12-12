const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Schematic = struct {
    size: usize,
    templates: []const []const u8,
    plans: []const []const u8,
    root: usize,
};

const T = Schematic;

const Lines = std.mem.TokenIterator(u8, .any);

fn readGrid(lines: *Lines, size: *usize) ![]u8 {
    const first = lines.next() orelse return error.Truncated;
    if (size.* == 0) size.* = first.len else if (first.len != size.*) return error.BadSize;
    const s = size.*;
    const grid = try alloc.alloc(u8, s * s);
    @memcpy(grid[0..s], first);
    for (1..s) |r| {
        const line = lines.next() orelse return error.Truncated;
        if (line.len != s) return error.BadSize;
        @memcpy(grid[r * s ..][0..s], line);
    }
    return grid;
}

pub fn parse(input: []const u8) !T {
    var names: std.ArrayList(u8) = .empty;
    var templates: std.ArrayList([]u8) = .empty;
    var plans: std.ArrayList([]const u8) = .empty;
    var size: usize = 0;
    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |header| {
        if (header.len != "Room \"X\":".len or !std.mem.startsWith(u8, header, "Room \"")) return error.BadHeader;
        try names.append(alloc, header[6]);
        try templates.append(alloc, try readGrid(&lines, &size));
        try plans.append(alloc, try readGrid(&lines, &size));
    }

    var index: [256]?u8 = @splat(null);
    for (names.items, 0..) |name, i| index[name] = @intCast(i);
    for (templates.items) |tmpl| {
        for (tmpl) |*c| c.* = index[c.*] orelse return error.UnknownRoom;
    }
    return .{
        .size = size,
        .templates = @ptrCast(try templates.toOwnedSlice(alloc)),
        .plans = try plans.toOwnedSlice(alloc),
        .root = index['T'] orelse return error.NoRootRoom,
    };
}

const inf = std.math.maxInt(u64);
const Port = struct { side: u2, pos: u64 };
const Block = struct { ports: []const Port, dist: []const u64 };

fn prune(a: std.mem.Allocator, ports: []const Port, dist: []const u64) !Block {
    const n = ports.len;
    var keep: std.ArrayList(usize) = .empty;
    for (0..n) |i| {
        for (0..n) |j| {
            if (i != j and dist[i * n + j] != inf) {
                try keep.append(a, i);
                break;
            }
        }
    }
    const m = keep.items.len;
    const kept = try a.alloc(Port, m);
    const d = try a.alloc(u64, m * m);
    for (keep.items, 0..) |i, x| {
        kept[x] = ports[i];
        for (keep.items, 0..) |j, y| d[x * m + y] = dist[i * n + j];
    }
    return .{ .ports = kept, .dist = d };
}

fn mundaneBlock(a: std.mem.Allocator, plan: []const u8, s: usize) !Block {
    var ports: std.ArrayList(Port) = .empty;
    var doors: std.ArrayList(usize) = .empty;
    for (0..4) |side| {
        for (0..s) |k| {
            const cell = switch (side) {
                0 => k,
                1 => k * s,
                2 => k * s + s - 1,
                else => (s - 1) * s + k,
            };
            if (plan[cell] != '.') continue;
            try ports.append(a, .{ .side = @intCast(side), .pos = k });
            try doors.append(a, cell);
            break;
        }
    }

    const n = doors.items.len;
    const dist = try a.alloc(u64, n * n);
    const steps = try a.alloc(u64, plan.len);
    const queue = try a.alloc(usize, plan.len);
    for (doors.items, 0..) |start, i| {
        @memset(steps, inf);
        steps[start] = 0;
        queue[0] = start;
        var head: usize = 0;
        var tail: usize = 1;
        while (head < tail) : (head += 1) {
            const c = queue[head];
            const x = c % s;
            const ns = [4]?usize{
                if (c >= s) c - s else null,
                if (c + s < plan.len) c + s else null,
                if (x > 0) c - 1 else null,
                if (x + 1 < s) c + 1 else null,
            };
            for (ns) |maybe| {
                const nc = maybe orelse continue;
                if (plan[nc] != '.' or steps[nc] != inf) continue;
                steps[nc] = steps[c] + 1;
                queue[tail] = nc;
                tail += 1;
            }
        }
        for (doors.items, 0..) |end, j| dist[i * n + j] = steps[end];
    }
    return prune(a, ports.items, dist);
}

const Visit = struct { d: u64, node: usize };

fn closer(_: void, x: Visit, y: Visit) std.math.Order {
    return std.math.order(x.d, y.d);
}

fn compose(a: std.mem.Allocator, tmpl: []const u8, prev: []const Block, s: usize, size: u64) !Block {
    const cells = s * s;
    const offs = try a.alloc(usize, cells + 1);
    offs[0] = 0;
    for (0..cells) |c| offs[c + 1] = offs[c] + prev[tmpl[c]].ports.len;
    const n = offs[cells];
    const cell_of = try a.alloc(usize, n);
    for (0..cells) |c| @memset(cell_of[offs[c]..offs[c + 1]], c);

    var ports: std.ArrayList(Port) = .empty;
    var nodes: std.ArrayList(usize) = .empty;
    for (0..cells) |c| {
        const r = c / s;
        const col = c % s;
        for (prev[tmpl[c]].ports, 0..) |p, k| {
            const outer = switch (p.side) {
                0 => r == 0,
                1 => col == 0,
                2 => col == s - 1,
                3 => r == s - 1,
            };
            if (!outer) continue;
            const offset: u64 = if (p.side == 0 or p.side == 3) col else r;
            try ports.append(a, .{ .side = p.side, .pos = offset * size + p.pos });
            try nodes.append(a, offs[c] + k);
        }
    }

    const m = nodes.items.len;
    const dist = try a.alloc(u64, m * m);
    const best = try a.alloc(u64, n);
    var queue: std.PriorityQueue(Visit, void, closer) = .empty;
    for (nodes.items, 0..) |src, i| {
        @memset(best, inf);
        best[src] = 0;
        try queue.push(a, .{ .d = 0, .node = src });
        while (queue.pop()) |v| {
            if (v.d > best[v.node]) continue;
            const c = cell_of[v.node];
            const b = prev[tmpl[c]];
            const k = v.node - offs[c];
            const np = b.ports.len;
            for (0..np) |k2| {
                const w = b.dist[k * np + k2];
                if (k2 == k or w == inf) continue;
                const to = offs[c] + k2;
                if (v.d + w < best[to]) {
                    best[to] = v.d + w;
                    try queue.push(a, .{ .d = v.d + w, .node = to });
                }
            }

            const p = b.ports[k];
            const r = c / s;
            const col = c % s;
            const nc = switch (p.side) {
                0 => if (r > 0) c - s else continue,
                1 => if (col > 0) c - 1 else continue,
                2 => if (col + 1 < s) c + 1 else continue,
                3 => if (r + 1 < s) c + s else continue,
            };
            for (prev[tmpl[nc]].ports, 0..) |q, k2| {
                if (q.side != 3 - p.side or q.pos != p.pos) continue;
                const to = offs[nc] + k2;
                if (v.d + 1 < best[to]) {
                    best[to] = v.d + 1;
                    try queue.push(a, .{ .d = v.d + 1, .node = to });
                }
            }
        }
        for (nodes.items, 0..) |dst, j| dist[i * m + j] = best[dst];
    }
    return prune(a, ports.items, dist);
}

fn fewestSteps(input: T, expansions: usize) !u64 {
    var arena: std.heap.ArenaAllocator = .init(alloc);
    defer arena.deinit();
    const a = arena.allocator();

    const rooms = input.plans.len;
    var blocks = try a.alloc(Block, rooms);
    for (input.plans, blocks) |plan, *b| b.* = try mundaneBlock(a, plan, input.size);

    var size: u64 = input.size;
    for (0..expansions + 1) |_| {
        const next = try a.alloc(Block, rooms);
        for (input.templates, next) |tmpl, *b| b.* = try compose(a, tmpl, blocks, input.size, size);
        blocks = next;
        size *= input.size;
    }

    const root = blocks[input.root];
    const n = root.ports.len;
    var best: u64 = inf;
    for (root.ports, 0..) |from, i| {
        if (from.side != 1) continue;
        for (root.ports, 0..) |to, j| {
            if (to.side == 2) best = @min(best, root.dist[i * n + j]);
        }
    }
    return if (best == inf) error.NoPath else best;
}

pub fn solve1(input: T) !u64 {
    return fewestSteps(input, 8);
}

pub fn solve2(input: T) !usize {
    _ = input;
    return 0;
}

test "example" {
    const input =
        \\Room "T":
        \\
        \\92tt9
        \\2929t
        \\TTt2T
        \\ttt29
        \\99t9t
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#...#
        \\##.##
        \\
        \\
        \\Room "t":
        \\
        \\t9tt9
        \\9t2tt
        \\t9t9t
        \\tt22t
        \\9tt29
        \\
        \\##.##
        \\##..#
        \\..#..
        \\#..##
        \\##.##
        \\
        \\
        \\Room "9":
        \\
        \\92229
        \\ttt9t
        \\t2ttt
        \\t9t29
        \\9tt9t
        \\
        \\##.##
        \\###.#
        \\..#..
        \\#.###
        \\##.##
        \\
        \\
        \\Room "2":
        \\
        \\92299
        \\222t2
        \\222t2
        \\9t222
        \\29229
        \\
        \\##.##
        \\#..##
        \\..#..
        \\##..#
        \\##.##
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(@as(u64, 40), try fewestSteps(parsed, 0));
    try std.testing.expectEqual(@as(u64, 19472200), try solve1(parsed));
}
