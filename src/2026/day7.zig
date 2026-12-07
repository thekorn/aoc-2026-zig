const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Point = [2]i64;

const Rule = struct {
    target: u32,
    how: union(enum) {
        at: Point,
        offset: struct { from: u32, by: Point },
        between: [2]u32,
    },
};

const Map = struct {
    names: [][]const u8,
    rules: []Rule,
};

const T = Map;

const Names = struct {
    index: std.StringHashMapUnmanaged(u32) = .empty,
    list: std.ArrayList([]const u8) = .empty,

    fn id(self: *Names, name: ?[]const u8) !u32 {
        const gop = try self.index.getOrPut(alloc, name orelse return error.BadLine);
        if (!gop.found_existing) {
            gop.value_ptr.* = @intCast(self.list.items.len);
            try self.list.append(alloc, gop.key_ptr.*);
        }
        return gop.value_ptr.*;
    }
};

fn expect(word: ?[]const u8, want: []const u8) !void {
    if (!std.mem.eql(u8, word orelse "", want)) return error.BadLine;
}

pub fn parse(input: []const u8) !T {
    var names: Names = .{};
    defer names.index.deinit(alloc);
    errdefer names.list.deinit(alloc);
    var rules: std.ArrayList(Rule) = .empty;
    errdefer rules.deinit(alloc);

    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |line| {
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        var rule: Rule = .{ .target = try names.id(words.next()), .how = undefined };
        try expect(words.next(), "is");
        const kind = words.next() orelse return error.BadLine;
        if (std.mem.eql(u8, kind, "at")) {
            rule.how = .{ .at = try parsePoint(words.next()) };
        } else if (std.mem.eql(u8, kind, "between")) {
            const a = try names.id(words.next());
            try expect(words.next(), "and");
            rule.how = .{ .between = .{ a, try names.id(words.next()) } };
        } else {
            const by = try parsePoint(kind);
            try expect(words.next(), "from");
            rule.how = .{ .offset = .{ .from = try names.id(words.next()), .by = by } };
        }
        try rules.append(alloc, rule);
    }
    return .{
        .names = try names.list.toOwnedSlice(alloc),
        .rules = try rules.toOwnedSlice(alloc),
    };
}

fn parsePoint(word: ?[]const u8) !Point {
    const s = word orelse return error.BadLine;
    const comma = std.mem.indexOfScalar(u8, s, ',') orelse return error.BadPoint;
    return .{ try std.fmt.parseInt(i64, s[0..comma], 10), try std.fmt.parseInt(i64, s[comma + 1 ..], 10) };
}

fn halfway(a: i64, b: i64) !i64 {
    return std.math.divExact(i64, a + b, 2) catch error.NotHalfway;
}

fn locateAll(m: Map, pos: []?Point) !void {
    @memset(pos, null);
    var changed = true;
    while (changed) {
        changed = false;
        for (m.rules) |r| {
            const p: Point = switch (r.how) {
                .at => |p| p,
                .offset => |o| if (pos[o.from]) |f| .{ f[0] + o.by[0], f[1] + o.by[1] } else continue,
                .between => |ab| if (pos[ab[0]] != null and pos[ab[1]] != null) .{
                    try halfway(pos[ab[0]].?[0], pos[ab[1]].?[0]),
                    try halfway(pos[ab[0]].?[1], pos[ab[1]].?[1]),
                } else continue,
            };
            if (pos[r.target]) |known| {
                if (!std.meta.eql(known, p)) return error.Conflict;
            } else {
                pos[r.target] = p;
                changed = true;
            }
        }
    }
}

fn locate(m: Map, name: []const u8) !Point {
    const pos = try alloc.alloc(?Point, m.names.len);
    defer alloc.free(pos);
    try locateAll(m, pos);
    for (m.names, pos) |n, p| if (std.mem.eql(u8, n, name)) return p orelse error.Unreachable;
    return error.UnknownLocation;
}

pub fn solve1(input: T) !Point {
    return locate(input, "SHOVEL");
}

pub fn solve2(input: T) !u64 {
    _ = input;
    return 0;
}

test "example" {
    const input =
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(Point{ 10185, 13797 }, try solve1(parsed));
}

test "repeated and unresolvable descriptions" {
    const input =
        \\SHOVEL is between A and B
        \\SHOVEL is +1,+1 from NOWHERE
        \\A is at 0,0
        \\B is +4,+2 from A
        \\B is between A and C
        \\C is at 8,4
    ;
    try std.testing.expectEqual(Point{ 2, 1 }, try solve1(try parse(input)));
    try std.testing.expectError(error.Conflict, solve1(try parse("A is at 0,0\nA is at 1,0")));
}
