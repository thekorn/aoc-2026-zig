const std = @import("std");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const T = []const u8;

pub fn parse(input: []const u8) !T {
    return input;
}

pub fn solve1(input: T) !usize {
    var total: usize = 0;
    var lines = std.mem.splitScalar(u8, input, '\n');
    while (lines.next()) |raw_line| {
        const barcode = std.mem.trimEnd(u8, raw_line, "\r");
        if (barcode.len == 0) continue;
        total += shortestPeriod(barcode);
    }
    return total;
}

fn shortestPeriod(barcode: []const u8) usize {
    period: for (1..barcode.len + 1) |length| {
        for (0..length) |offset| {
            var known: ?u8 = null;
            var i = offset;
            while (i < barcode.len) : (i += length) {
                const color = barcode[i];
                if (color == '?') continue;
                if (known) |previous| {
                    if (color != previous) continue :period;
                } else {
                    known = color;
                }
            }
        }
        return length;
    }
    unreachable;
}

pub fn solve2(input: T) !usize {
    const barcode = try alloc.alloc(u8, input.len);
    defer alloc.free(barcode);

    var length: usize = 0;
    for (input) |color| {
        if (color == '\n' or color == '\r') continue;
        barcode[length] = color;
        length += 1;
    }
    return shortestPeriod(barcode[0..length]);
}

test "example" {
    const input =
        \\rgbrgbrgbr
        \\?rv
        \\o??v???y
        \\??bg?v??
        \\??b?????
        \\???
    ;
    try std.testing.expectEqual(16, try solve1(try parse(input)));
}

test "partial repeats and conflicting known colors" {
    try std.testing.expectEqual(2, try solve1("rbrbr\n"));
    try std.testing.expectEqual(3, try solve1("r?g\n"));
    try std.testing.expectEqual(1, try solve1("????\r\n"));
}

test "part 2 example" {
    const input =
        \\rro??
        \\?g
        \\?g???
        \\??r?????
        \\??g?
        \\??
        \\yy?v?o
        \\???v
        \\b?g??
        \\?y??v?or
        \\????r?o
        \\??
        \\?????
        \\?r??v?r
    ;
    try std.testing.expectEqual(16, try solve2(try parse(input)));
}

test "part 2 joins across line boundaries" {
    try std.testing.expectEqual(3, try solve2("r?\ng\r\n"));
    try std.testing.expectEqual(2, try solve2("rb\nrbr\n"));
}
