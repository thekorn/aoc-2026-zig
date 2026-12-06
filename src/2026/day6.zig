const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Graph = struct {
    ids: []u64,
    adj: [][4]u32,
    deg: []u8,
};

const T = Graph;

pub fn parse(input: []const u8) !T {
    var index: std.AutoHashMapUnmanaged(u64, u32) = .empty;
    defer index.deinit(alloc);
    var ids: std.ArrayList(u64) = .empty;
    errdefer ids.deinit(alloc);
    var adj: std.ArrayList([4]u32) = .empty;
    errdefer adj.deinit(alloc);
    var deg: std.ArrayList(u8) = .empty;
    errdefer deg.deinit(alloc);

    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |line| {
        var fields = std.mem.tokenizeAny(u8, line, "-, ");
        var from: ?u32 = null;
        while (fields.next()) |tok| {
            const id = try std.fmt.parseInt(u64, tok, 10);
            const gop = try index.getOrPut(alloc, id);
            if (!gop.found_existing) {
                gop.value_ptr.* = @intCast(ids.items.len);
                try ids.append(alloc, id);
                try adj.append(alloc, undefined);
                try deg.append(alloc, 0);
            }
            const node = gop.value_ptr.*;
            if (from) |a| {
                try connect(adj.items, deg.items, a, node);
                try connect(adj.items, deg.items, node, a);
            } else from = node;
        }
    }
    return .{
        .ids = try ids.toOwnedSlice(alloc),
        .adj = try adj.toOwnedSlice(alloc),
        .deg = try deg.toOwnedSlice(alloc),
    };
}

fn connect(adj: [][4]u32, deg: []u8, a: u32, b: u32) !void {
    if (std.mem.indexOfScalar(u32, adj[a][0..deg[a]], b) != null) return;
    if (deg[a] == 4) return error.TooManyNeighbors;
    adj[a][deg[a]] = b;
    deg[a] += 1;
}

fn distancesFrom(g: Graph, start: u32, dist: []u32, queue: []u32) void {
    @memset(dist, std.math.maxInt(u32));
    dist[start] = 0;
    queue[0] = start;
    var head: usize = 0;
    var tail: usize = 1;
    while (head < tail) : (head += 1) {
        const n = queue[head];
        for (g.adj[n][0..g.deg[n]]) |m| if (dist[m] == std.math.maxInt(u32)) {
            dist[m] = dist[n] + 1;
            queue[tail] = m;
            tail += 1;
        };
    }
}

const Corners = struct {
    nodes: [4]u32,
    distances: []u32,
};

fn corners(g: Graph) !Corners {
    const n = g.ids.len;
    const distances = try alloc.alloc(u32, 4 * n);
    errdefer alloc.free(distances);
    const queue = try alloc.alloc(u32, n);
    defer alloc.free(queue);

    var c: Corners = .{ .nodes = undefined, .distances = distances };
    var count: usize = 0;
    for (g.deg, 0..) |d, i| if (d == 2) {
        if (count == 4) return error.NotASquareGrid;
        c.nodes[count] = @intCast(i);
        distancesFrom(g, @intCast(i), distances[count * n ..][0..n], queue);
        count += 1;
    };
    if (count != 4) return error.NotASquareGrid;
    return c;
}

fn nodeOf(g: Graph, id: u64) !usize {
    return std.mem.indexOfScalar(u64, g.ids, id) orelse error.UnknownLight;
}

pub fn solve1(input: T) !u64 {
    const c = try corners(input);
    defer alloc.free(c.distances);
    const n = input.ids.len;
    for (0..n) |i| {
        const d = c.distances[i];
        if (c.distances[n + i] == d and c.distances[2 * n + i] == d and c.distances[3 * n + i] == d) return input.ids[i];
    }
    return error.NoMiddle;
}

const Point = [2]i64;

fn place(g: Graph, anchors: [3]Point, id: u64) !Point {
    const c = try corners(g);
    defer alloc.free(c.distances);
    const n = g.ids.len;

    // B is a corner next to A: the side length is the shorter corner distance.
    var b: usize = 1;
    for (2..4) |k| if (c.distances[c.nodes[k]] < c.distances[c.nodes[b]]) {
        b = k;
    };
    const side: i64 = c.distances[c.nodes[b]];

    const grid = struct {
        fn at(distances: []u32, len: usize, k: usize, s: i64, i: usize) Point {
            const da: i64 = distances[i];
            const db: i64 = distances[k * len + i];
            return .{ @divExact(da + db - s, 2), @divExact(da - db + s, 2) };
        }
    }.at;

    const p0 = grid(c.distances, n, b, side, try nodeOf(g, 1));
    const p1 = grid(c.distances, n, b, side, try nodeOf(g, 2));
    const p2 = grid(c.distances, n, b, side, try nodeOf(g, 3));
    const p = grid(c.distances, n, b, side, try nodeOf(g, id));

    // Solve p - p0 = (x * u + y * v) / determinant.
    const u: Point = .{ p1[0] - p0[0], p1[1] - p0[1] };
    const v: Point = .{ p2[0] - p0[0], p2[1] - p0[1] };
    const d: Point = .{ p[0] - p0[0], p[1] - p0[1] };
    const determinant = u[0] * v[1] - v[0] * u[1];
    if (determinant == 0) return error.CollinearAnchors;
    const x = d[0] * v[1] - v[0] * d[1];
    const y = u[0] * d[1] - d[0] * u[1];

    var out: Point = undefined;
    for (0..2) |axis| {
        const num = anchors[0][axis] * determinant +
            x * (anchors[1][axis] - anchors[0][axis]) +
            y * (anchors[2][axis] - anchors[0][axis]);
        out[axis] = std.math.divExact(i64, num, determinant) catch return error.OffGrid;
    }
    return out;
}

pub fn solve2(input: T) !Point {
    return place(input, .{ .{ 47, 30 }, .{ 29, 59 }, .{ 56, 35 } }, 2026);
}

test "example" {
    const input =
        \\7-8
        \\6-9,8
        \\1-4,6
        \\5-7,6,2
        \\9-2,4
        \\3-1
        \\8-3
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(@as(u64, 6), try solve1(parsed));
    try std.testing.expectEqual(Point{ 12, 22 }, try place(parsed, .{ .{ 11, 20 }, .{ 10, 22 }, .{ 12, 20 } }, 7));
}
