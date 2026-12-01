const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const T = []usize;

pub fn parse(input: []const u8) !T {
    var lines = std.mem.splitAny(u8, input, "\n");
    var items: std.array_list.Aligned(usize, null) = .empty;
    defer items.deinit(alloc);
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        try items.append(alloc, try std.fmt.parseInt(usize, line, 10));
    }
    return items.toOwnedSlice(alloc);
}

pub fn solve1(input: T) !usize {
    return productOfThree(input, .most);
}

pub fn solve2(input: T) !usize {
    return productOfThree(input, .least);
}

fn productOfThree(input: T, comptime frequency: enum { most, least }) !usize {
    var counts = std.AutoHashMap(usize, usize).init(alloc);
    defer counts.deinit();

    for (input) |i| {
        const entry = try counts.getOrPut(i);
        if (!entry.found_existing) {
            entry.value_ptr.* = 0;
        }

        entry.value_ptr.* += 1;
    }

    const Entry = std.AutoHashMap(usize, usize).Entry;
    var entries: std.array_list.Aligned(Entry, null) = .empty;
    defer entries.deinit(alloc);
    var it = counts.iterator();
    while (it.next()) |entry| try entries.append(alloc, entry);

    std.mem.sort(Entry, entries.items, {}, struct {
        fn lessThan(_: void, a: Entry, b: Entry) bool {
            return switch (frequency) {
                .most => a.value_ptr.* > b.value_ptr.*,
                .least => a.value_ptr.* < b.value_ptr.*,
            };
        }
    }.lessThan);

    var product: usize = 1;
    for (entries.items[0..3]) |entry| product *= entry.key_ptr.*;
    return product;
}

test "example" {
    const input =
        \\57
        \\57
        \\55
        \\57
        \\76
        \\78
        \\57
        \\45
        \\43
        \\78
        \\43
        \\76
        \\43
        \\78
        \\57
        \\45
        \\57
        \\76
        \\43
        \\43
        \\76
    ;
    const parsed = try parse(input);

    try std.testing.expectEqual(186276, try solve1(parsed));
    try std.testing.expectEqual(193050, try solve2(parsed));
}
