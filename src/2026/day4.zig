const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const T = [][]const u8;

pub fn parse(input: []const u8) !T {
    var barcodes: std.ArrayList([]const u8) = .empty;
    errdefer barcodes.deinit(alloc);
    var it = std.mem.tokenizeAny(u8, input, "\r\n");
    while (it.next()) |line| try barcodes.append(alloc, line);
    return barcodes.toOwnedSlice(alloc);
}

fn minInstructions(barcode: []const u8, slots: []u8) usize {
    period: for (1..barcode.len) |p| {
        @memset(slots[0..p], '?');
        for (barcode, 0..) |c, i| {
            if (c == '?') continue;
            const slot = &slots[i % p];
            if (slot.* == '?') slot.* = c else if (slot.* != c) continue :period;
        }
        return p;
    }
    return @max(barcode.len, 1);
}

pub fn solve1(input: T) !usize {
    var max_len: usize = 0;
    for (input) |barcode| max_len = @max(max_len, barcode.len);
    const slots = try alloc.alloc(u8, max_len);
    defer alloc.free(slots);

    var total: usize = 0;
    for (input) |barcode| total += minInstructions(barcode, slots);
    return total;
}

pub fn solve2(input: T) !usize {
    const barcode = try std.mem.concat(alloc, u8, input);
    defer alloc.free(barcode);
    const slots = try alloc.alloc(u8, barcode.len);
    defer alloc.free(slots);
    return minInstructions(barcode, slots);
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
    const parsed = try parse(input);
    try std.testing.expectEqual(@as(usize, 16), try solve1(parsed));
}

test "part 2: example" {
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
    try std.testing.expectEqual(@as(usize, 16), try solve2(try parse(input)));
}

test "period need not divide length" {
    try std.testing.expectEqual(@as(usize, 5), try solve1(try parse("o??v???y")));
    try std.testing.expectEqual(@as(usize, 3), try solve1(try parse("r???g")));
}
