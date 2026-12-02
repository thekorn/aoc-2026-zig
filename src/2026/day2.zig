const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const colors = "roygbv";

const T = []u8;

pub fn parse(input: []const u8) !T {
    const program = std.mem.trim(u8, input, &std.ascii.whitespace);
    const steps = try alloc.alloc(u8, program.len);
    errdefer alloc.free(steps);
    for (program, steps) |c, *step| {
        step.* = @intCast(std.mem.indexOfScalar(u8, colors, c) orelse return error.InvalidColor);
    }
    return steps;
}

pub fn solve1(input: T) !usize {
    var pos: u8 = 0;
    var total: usize = 0;
    for (input) |target| {
        const d = (target + colors.len - pos) % colors.len;
        total += if (d == 0) colors.len else d;
        pos = target;
    }
    return total;
}

pub fn solve2(input: T) !usize {
    var counts: [colors.len]usize = @splat(0);
    for (input) |c| counts[c] += 1;

    var pos: usize = 0;
    var total: usize = 0;
    for (input) |_| {
        var d: usize = colors.len;
        while (counts[(pos + d) % colors.len] == 0) d -= 1;
        pos = (pos + d) % colors.len;
        counts[pos] -= 1;
        total += d;
    }
    return total;
}

test "example obbvb" {
    try std.testing.expectEqual(16, try solve1(try parse("obbvb")));
}

test "example roygbv" {
    try std.testing.expectEqual(11, try solve1(try parse("roygbv")));
}

test "example vbgyor" {
    try std.testing.expectEqual(30, try solve1(try parse("vbgyor")));
}

test "example vvvvvv" {
    try std.testing.expectEqual(35, try solve1(try parse("vvvvvv")));
}

test "example 2 rybryb" {
    try std.testing.expectEqual(32, try solve2(try parse("rybryb")));
}

test "example 2 vrvbvg" {
    try std.testing.expectEqual(33, try solve2(try parse("vrvbvg")));
}

test "example 2 groovyyoyo" {
    try std.testing.expectEqual(55, try solve2(try parse("groovyyoyo")));
}

test "example 2 roygbvroygbvroygbv" {
    try std.testing.expectEqual(103, try solve2(try parse("roygbvroygbvroygbv")));
}
