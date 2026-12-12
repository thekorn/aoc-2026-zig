const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Region = struct {
    tiles: []const u8,
    width: usize,
};

const T = []const Region;

pub fn parse(input: []const u8) !T {
    var regions: std.ArrayList(Region) = .empty;
    var tiles: std.ArrayList(u8) = .empty;
    var width: usize = 0;
    var lines = std.mem.splitScalar(u8, input, '\n');
    while (true) {
        const next = lines.next();
        const line = if (next) |l| std.mem.trimEnd(u8, l, "\r") else "";
        if (line.len == 0) {
            if (tiles.items.len > 0) {
                try regions.append(alloc, .{ .tiles = try tiles.toOwnedSlice(alloc), .width = width });
                width = 0;
            }
            if (next == null) break;
            continue;
        }
        if (width == 0) width = line.len else if (line.len != width) return error.RaggedRegion;
        try tiles.appendSlice(alloc, line);
    }
    return regions.toOwnedSlice(alloc);
}

const unreachable_cost = std.math.maxInt(u32);

fn distances(region: Region, start: usize, dist: []u32, queue: []usize) void {
    @memset(dist, unreachable_cost);
    dist[start] = 0;
    queue[0] = start;
    var head: usize = 0;
    var tail: usize = 1;
    const w = region.width;
    while (head < tail) : (head += 1) {
        const c = queue[head];
        const x = c % w;
        const ns = [4]?usize{
            if (c >= w) c - w else null,
            if (c + w < region.tiles.len) c + w else null,
            if (x > 0) c - 1 else null,
            if (x + 1 < w) c + 1 else null,
        };
        for (ns) |maybe| {
            const n = maybe orelse continue;
            if (region.tiles[n] == '#' or dist[n] != unreachable_cost) continue;
            dist[n] = dist[c] + 1;
            queue[tail] = n;
            tail += 1;
        }
    }
}

fn assign(cost: []const u32, rows: usize, cols: usize) !u64 {
    if (rows > cols) return error.TooFewShelters;
    const inf = std.math.maxInt(i64);
    const u = try alloc.alloc(i64, rows + 1);
    defer alloc.free(u);
    const v = try alloc.alloc(i64, cols + 1);
    defer alloc.free(v);
    const p = try alloc.alloc(usize, cols + 1);
    defer alloc.free(p);
    const way = try alloc.alloc(usize, cols + 1);
    defer alloc.free(way);
    const slack = try alloc.alloc(i64, cols + 1);
    defer alloc.free(slack);
    const used = try alloc.alloc(bool, cols + 1);
    defer alloc.free(used);
    @memset(u, 0);
    @memset(v, 0);
    @memset(p, 0);
    @memset(way, 0);

    for (1..rows + 1) |i| {
        p[0] = i;
        var j0: usize = 0;
        @memset(slack, inf);
        @memset(used, false);
        while (true) {
            used[j0] = true;
            const r = p[j0];
            var delta: i64 = inf;
            var j1: usize = 0;
            for (1..cols + 1) |j| {
                if (used[j]) continue;
                const cur = @as(i64, cost[(r - 1) * cols + j - 1]) - u[r] - v[j];
                if (cur < slack[j]) {
                    slack[j] = cur;
                    way[j] = j0;
                }
                if (slack[j] < delta) {
                    delta = slack[j];
                    j1 = j;
                }
            }
            for (0..cols + 1) |j| {
                if (used[j]) {
                    u[p[j]] += delta;
                    v[j] -= delta;
                } else slack[j] -= delta;
            }
            j0 = j1;
            if (p[j0] == 0) break;
        }
        while (j0 != 0) {
            const j1 = way[j0];
            p[j0] = p[j1];
            j0 = j1;
        }
    }

    var total: u64 = 0;
    for (1..cols + 1) |j| {
        if (p[j] == 0) continue;
        const c = cost[(p[j] - 1) * cols + j - 1];
        if (c == unreachable_cost) return error.UnreachableShelter;
        total += c;
    }
    return total;
}

fn minMoves(region: Region) !u64 {
    var robots: std.ArrayList(usize) = .empty;
    defer robots.deinit(alloc);
    var shelters: std.ArrayList(usize) = .empty;
    defer shelters.deinit(alloc);
    for (region.tiles, 0..) |t, i| switch (t) {
        '@' => try robots.append(alloc, i),
        'S' => try shelters.append(alloc, i),
        else => {},
    };

    const dist = try alloc.alloc(u32, region.tiles.len);
    defer alloc.free(dist);
    const queue = try alloc.alloc(usize, region.tiles.len);
    defer alloc.free(queue);
    const cost = try alloc.alloc(u32, robots.items.len * shelters.items.len);
    defer alloc.free(cost);
    for (robots.items, 0..) |r, i| {
        distances(region, r, dist, queue);
        for (shelters.items, 0..) |s, j| cost[i * shelters.items.len + j] = dist[s];
    }
    return assign(cost, robots.items.len, shelters.items.len);
}

pub fn solve1(input: T) !u64 {
    var product: u64 = 1;
    for (input) |region| product *= try minMoves(region);
    return product;
}

const Robot = struct {
    moves: []u32,
    shelter: []bool,

    fn size(r: Robot) usize {
        return r.shelter.len;
    }
};

fn compartment(a: std.mem.Allocator, region: Region, start: usize, owner: []u32) !Robot {
    const w = region.width;
    if (owner[start] != unreachable_cost) return error.SharedCompartment;
    var cells: std.ArrayList(usize) = .empty;
    try cells.append(a, start);
    owner[start] = 0;
    var head: usize = 0;
    while (head < cells.items.len) : (head += 1) {
        const c = cells.items[head];
        for ([_]usize{ c - w, c + w, c - 1, c + 1 }) |n| {
            if (region.tiles[n] == '#' or owner[n] != unreachable_cost) continue;
            owner[n] = @intCast(cells.items.len);
            try cells.append(a, n);
        }
    }
    const r: Robot = .{
        .moves = try a.alloc(u32, 4 * cells.items.len),
        .shelter = try a.alloc(bool, cells.items.len),
    };
    for (cells.items, 0..) |c, i| {
        r.shelter[i] = region.tiles[c] == 'S';
        for ([_]usize{ c - w, c + w, c - 1, c + 1 }, 0..) |n, d| {
            r.moves[4 * i + d] = if (region.tiles[n] == '#') @intCast(i) else owner[n];
        }
    }
    return r;
}

fn pairTable(a: std.mem.Allocator, ra: Robot, rb: Robot) ![]u32 {
    const n = ra.size() * rb.size();
    const dist = try a.alloc(u32, n);
    @memset(dist, unreachable_cost);
    const offsets = try a.alloc(u32, n + 1);
    @memset(offsets, 0);
    for (0..n) |s| for (0..4) |d| {
        offsets[pairStep(ra, rb, s, d) + 1] += 1;
    };
    for (1..n + 1) |i| offsets[i] += offsets[i - 1];
    const fill = try a.dupe(u32, offsets[0..n]);
    const sources = try a.alloc(u32, 4 * n);
    for (0..n) |s| for (0..4) |d| {
        const t = pairStep(ra, rb, s, d);
        sources[fill[t]] = @intCast(s);
        fill[t] += 1;
    };

    const queue = try a.alloc(u32, n);
    var tail: usize = 0;
    for (0..n) |s| if (ra.shelter[s / rb.size()] and rb.shelter[s % rb.size()]) {
        dist[s] = 0;
        queue[tail] = @intCast(s);
        tail += 1;
    };
    var head: usize = 0;
    while (head < tail) : (head += 1) {
        const s = queue[head];
        for (sources[offsets[s]..offsets[s + 1]]) |p| {
            if (dist[p] != unreachable_cost) continue;
            dist[p] = dist[s] + 1;
            queue[tail] = p;
            tail += 1;
        }
    }
    return dist;
}

fn pairStep(ra: Robot, rb: Robot, s: usize, d: usize) usize {
    return ra.moves[4 * (s / rb.size()) + d] * rb.size() + rb.moves[4 * (s % rb.size()) + d];
}

const Node = struct { f: u32, g: u32, key: u64 };

fn byF(_: void, x: Node, y: Node) std.math.Order {
    if (x.f != y.f) return std.math.order(x.f, y.f);
    return std.math.order(y.g, x.g);
}

fn broadcastMoves(region: Region) !u64 {
    var arena: std.heap.ArenaAllocator = .init(alloc);
    defer arena.deinit();
    const a = arena.allocator();

    const owner = try a.alloc(u32, region.tiles.len);
    @memset(owner, unreachable_cost);
    var robots: std.ArrayList(Robot) = .empty;
    for (region.tiles, 0..) |t, i| {
        if (t == '@') try robots.append(a, try compartment(a, region, i, owner));
    }
    const rs = robots.items;
    if (rs.len == 0) return 0;

    const strides = try a.alloc(u64, rs.len);
    var radix: u64 = 1;
    for (rs, strides) |r, *s| {
        s.* = radix;
        radix = try std.math.mul(u64, radix, r.size());
    }

    const Pair = struct { i: usize, j: usize, dist: []u32 };
    var pairs: std.ArrayList(Pair) = .empty;
    for (0..rs.len) |i| for (i..rs.len) |j| {
        if (i == j and rs.len > 1) continue;
        try pairs.append(a, .{ .i = i, .j = j, .dist = try pairTable(a, rs[i], rs[j]) });
    };

    const pos = try a.alloc(u32, rs.len);
    const moved = try a.alloc(u32, rs.len);
    var best: std.AutoHashMapUnmanaged(u64, u32) = .empty;
    var open: std.PriorityQueue(Node, void, byF) = .empty;

    const start: u64 = 0;
    try best.put(a, start, 0);
    try open.push(a, .{ .f = 0, .g = 0, .key = start });
    while (open.pop()) |node| {
        if (node.g > best.get(node.key).?) continue;
        var k = node.key;
        for (rs, pos) |r, *p| {
            p.* = @intCast(k % r.size());
            k /= r.size();
        }
        for (rs, pos) |r, p| {
            if (!r.shelter[p]) break;
        } else return node.g;

        for (0..4) |d| {
            var key: u64 = 0;
            for (rs, pos, moved, strides) |r, p, *n, s| {
                n.* = r.moves[4 * p + d];
                key += n.* * s;
            }
            const g = node.g + 1;
            const entry = try best.getOrPut(a, key);
            if (entry.found_existing and entry.value_ptr.* <= g) continue;
            entry.value_ptr.* = g;
            var h: u32 = 0;
            for (pairs.items) |pr| h = @max(h, pr.dist[moved[pr.i] * rs[pr.j].size() + moved[pr.j]]);
            if (h == unreachable_cost) continue;
            try open.push(a, .{ .f = g + h, .g = g, .key = key });
        }
    }
    return error.NoSolution;
}

pub fn solve2(input: T) !u64 {
    var product: u64 = 1;
    for (input) |region| product *= try broadcastMoves(region);
    return product;
}

test "example" {
    const input =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
        \\
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
        \\
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(@as(u64, 28), try minMoves(parsed[0]));
    try std.testing.expectEqual(@as(u64, 36), try minMoves(parsed[1]));
    try std.testing.expectEqual(@as(u64, 48), try minMoves(parsed[2]));
    try std.testing.expectEqual(@as(u64, 48384), try solve1(parsed));

    try std.testing.expectEqual(@as(u64, 21), try broadcastMoves(parsed[0]));
    try std.testing.expectEqual(@as(u64, 16), try broadcastMoves(parsed[1]));
    try std.testing.expectEqual(@as(u64, 34), try broadcastMoves(parsed[2]));
    try std.testing.expectEqual(@as(u64, 21 * 16 * 34), try solve2(parsed));
}
