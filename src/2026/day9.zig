const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Board = struct {
    tiles: []const u8,
    width: usize,
    height: usize,
};

const T = Board;

pub fn parse(input: []const u8) !T {
    var tiles: std.ArrayList(u8) = .empty;
    errdefer tiles.deinit(alloc);
    var width: usize = 0;
    var height: usize = 0;
    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |line| : (height += 1) {
        if (height == 0) width = line.len else if (line.len != width) return error.RaggedBoard;
        try tiles.appendSlice(alloc, line);
    }
    return .{ .tiles = try tiles.toOwnedSlice(alloc), .width = width, .height = height };
}

const up: u4 = 1;
const right: u4 = 2;
const down: u4 = 4;
const left: u4 = 8;

const Shape = struct { char: u8, dirs: u4, cost: u64 };

const shapes = [_]Shape{
    .{ .char = '|', .dirs = up | down, .cost = 2 },
    .{ .char = '-', .dirs = left | right, .cost = 3 },
    .{ .char = 'F', .dirs = down | right, .cost = 5 },
    .{ .char = '7', .dirs = down | left, .cost = 7 },
    .{ .char = 'L', .dirs = up | right, .cost = 11 },
    .{ .char = 'J', .dirs = up | left, .cost = 13 },
};

const unknown: u8 = 0;
const off: u8 = 1;
const on: u8 = 2;

const Solver = struct {
    w: usize,
    open: []bool,
    total: usize,
    edges: []u8,
    work: std.ArrayList(usize) = .empty,
    seen: []bool,

    fn init(board: T) !Solver {
        const w = board.width + 2;
        const n = w * (board.height + 2);
        var s: Solver = .{
            .w = w,
            .open = try alloc.alloc(bool, n),
            .total = 0,
            .edges = try alloc.alloc(u8, 2 * n),
            .seen = try alloc.alloc(bool, n),
        };
        @memset(s.open, false);
        @memset(s.edges, unknown);
        for (board.tiles, 0..) |t, i| {
            const c = s.cellOf(i % board.width, i / board.width);
            s.open[c] = t != '#';
            if (t != '#') s.total += 1;
        }
        for (s.edges, 0..) |*e, i| {
            const a = i / 2;
            const b = if (i % 2 == 0) a + 1 else a + w;
            if (!s.open[a] or (b < n and !s.open[b])) e.* = off;
        }
        for (board.tiles, 0..) |t, i| {
            if (t == '#' or t == '.') continue;
            const shape = for (shapes) |sh| {
                if (sh.char == t) break sh;
            } else return error.BadTile;
            const c = s.cellOf(i % board.width, i / board.width);
            for (s.edgesOf(c), 0..) |e, k| try s.set(e, if (shape.dirs & (@as(u4, 1) << @intCast(k)) != 0) on else off);
        }
        for (0..n) |c| try s.work.append(alloc, c);
        return s;
    }

    fn deinit(s: *Solver) void {
        alloc.free(s.open);
        alloc.free(s.edges);
        alloc.free(s.seen);
        s.work.deinit(alloc);
    }

    fn cellOf(s: Solver, x: usize, y: usize) usize {
        return (y + 1) * s.w + x + 1;
    }

    fn edgesOf(s: Solver, c: usize) [4]usize {
        return .{ 2 * (c - s.w) + 1, 2 * c, 2 * c + 1, 2 * (c - 1) };
    }

    fn neighbor(s: Solver, c: usize, k: usize) usize {
        return switch (k) {
            0 => c - s.w,
            1 => c + 1,
            2 => c + s.w,
            else => c - 1,
        };
    }

    fn degree(s: Solver, c: usize) usize {
        var d: usize = 0;
        for (s.edgesOf(c)) |e| d += @intFromBool(s.edges[e] == on);
        return d;
    }

    fn set(s: *Solver, e: usize, v: u8) !void {
        if (s.edges[e] == v) return;
        if (s.edges[e] != unknown) return error.Contradiction;
        s.edges[e] = v;
        const a = e / 2;
        try s.work.append(alloc, a);
        try s.work.append(alloc, if (e % 2 == 0) a + 1 else a + s.w);
    }

    fn propagate(s: *Solver) !void {
        while (s.work.pop()) |c| {
            if (!s.open[c]) continue;
            var n_on: usize = 0;
            var n_unknown: usize = 0;
            for (s.edgesOf(c)) |e| switch (s.edges[e]) {
                on => n_on += 1,
                unknown => n_unknown += 1,
                else => {},
            };
            if (n_on > 2 or n_on + n_unknown < 2) return error.Contradiction;
            if (n_unknown == 0) continue;
            const fill: ?u8 = if (n_on == 2) off else if (n_on + n_unknown == 2) on else null;
            if (fill) |v| for (s.edgesOf(c)) |e| {
                if (s.edges[e] == unknown) try s.set(e, v);
            };
        }
    }

    fn walk(s: *Solver, start: usize) struct { end: usize, len: usize } {
        var prev = start;
        var cur = start;
        var len: usize = 1;
        s.seen[start] = true;
        outer: while (true) {
            for (s.edgesOf(cur), 0..) |e, k| {
                const next = s.neighbor(cur, k);
                if (s.edges[e] != on or next == prev or next == start) continue;
                prev = cur;
                cur = next;
                s.seen[cur] = true;
                len += 1;
                continue :outer;
            }
            return .{ .end = cur, .len = len };
        }
    }

    fn forbidSmallLoops(s: *Solver) !bool {
        @memset(s.seen, false);
        var changed = false;
        for (0..s.open.len) |c| {
            if (!s.open[c] or s.seen[c] or s.degree(c) != 1) continue;
            const r = s.walk(c);
            if (r.len == s.total) continue;
            for (s.edgesOf(c), 0..) |e, k| {
                if (s.neighbor(c, k) == r.end and s.edges[e] == unknown) {
                    try s.set(e, off);
                    changed = true;
                }
            }
        }
        for (0..s.open.len) |c| {
            if (s.open[c] and !s.seen[c] and s.degree(c) == 2 and s.walk(c).len != s.total) return error.Contradiction;
        }
        return changed;
    }

    fn settle(s: *Solver) !void {
        try s.propagate();
        while (try s.forbidSmallLoops()) try s.propagate();
    }

    fn search(s: *Solver) !bool {
        s.settle() catch |err| switch (err) {
            error.Contradiction => {
                s.work.clearRetainingCapacity();
                return false;
            },
            else => return err,
        };
        const guess = pick: {
            var fallback: ?usize = null;
            for (0..s.open.len) |c| {
                if (!s.open[c]) continue;
                for (s.edgesOf(c)) |e| if (s.edges[e] == unknown) {
                    if (s.degree(c) == 1) break :pick e;
                    fallback = fallback orelse e;
                };
            }
            break :pick fallback orelse return true;
        };
        const backup = try alloc.dupe(u8, s.edges);
        defer alloc.free(backup);
        try s.set(guess, on);
        if (try s.search()) return true;
        @memcpy(s.edges, backup);
        try s.set(guess, off);
        return s.search();
    }

    fn printTime(s: Solver) u64 {
        var total: u64 = 0;
        for (0..s.open.len) |c| {
            if (!s.open[c] or s.degree(c) != 2) continue;
            var dirs: u4 = 0;
            for (s.edgesOf(c), 0..) |e, k| {
                if (s.edges[e] == on) dirs |= @as(u4, 1) << @intCast(k);
            }
            const shape = for (shapes) |sh| {
                if (sh.dirs == dirs) break sh;
            } else unreachable;
            const x = c % s.w - 1;
            const y = c / s.w - 1;
            total += shape.cost * (1 + y + 1000 * x);
        }
        return total;
    }
};

pub fn solve1(input: T) !u64 {
    var s = try Solver.init(input);
    defer s.deinit();
    try s.propagate();
    return s.printTime();
}

pub fn solve2(input: T) !u64 {
    var s = try Solver.init(input);
    defer s.deinit();
    if (!try s.search()) return error.NoSolution;
    return s.printTime();
}

test "example" {
    const small = try parse(
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    );
    try std.testing.expectEqual(@as(u64, 290521), try solve1(small));
    try std.testing.expectEqual(@as(u64, 662985), try solve2(small));

    try std.testing.expectEqual(@as(u64, 50104), try solve1(try parse(
        \\F-7
        \\|#|
        \\L-J
    )));

    const large = try parse(
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    );
    try std.testing.expectEqual(@as(u64, 1853455), try solve1(large));
    try std.testing.expectEqual(@as(u64, 2663193), try solve2(large));
}
