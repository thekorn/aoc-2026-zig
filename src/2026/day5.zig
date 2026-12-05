const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Button = union(enum) {
    append: []const u8,
    mul: u64,
    div: u64,
    replace: struct { from: []const u8, to: []const u8 },
    oct,
    bksp,
};

const T = []Button;

pub fn parse(input: []const u8) !T {
    var buttons: std.ArrayList(Button) = .empty;
    errdefer buttons.deinit(alloc);
    var it = std.mem.tokenizeAny(u8, input, "[] \r\n");
    while (it.next()) |tok| {
        const button: Button = if (std.mem.eql(u8, tok, "oct"))
            .oct
        else if (std.mem.eql(u8, tok, "bksp"))
            .bksp
        else if (tok[0] == '*')
            .{ .mul = try std.fmt.parseInt(u64, tok[1..], 10) }
        else if (tok[0] == '/')
            .{ .div = try std.fmt.parseInt(u64, tok[1..], 10) }
        else if (std.mem.indexOf(u8, tok, "->")) |i|
            .{ .replace = .{ .from = tok[0..i], .to = tok[i + 2 ..] } }
        else
            .{ .append = tok };
        try buttons.append(alloc, button);
    }
    return buttons.toOwnedSlice(alloc);
}

fn press(button: Button, value: u64) !u64 {
    var buf: [64]u8 = undefined;
    var out: [256]u8 = undefined;
    return switch (button) {
        .append => |a| if (value == 0)
            try std.fmt.parseInt(u64, a, 10)
        else
            try std.fmt.parseInt(u64, try std.fmt.bufPrint(&out, "{d}{s}", .{ value, a }), 10),
        .mul => |a| try std.math.mul(u64, value, a),
        .div => |a| value / a,
        .replace => |r| blk: {
            const digits = try std.fmt.bufPrint(&buf, "{d}", .{value});
            const n = std.mem.replace(u8, digits, r.from, r.to, &out);
            break :blk try std.fmt.parseInt(u64, out[0 .. digits.len + n * r.to.len - n * r.from.len], 10);
        },
        .oct => try std.fmt.parseInt(u64, try std.fmt.bufPrint(&buf, "{o}", .{value}), 10),
        .bksp => value / 10,
    };
}

fn sumReachable(buttons: T, presses: ?usize, max_value: ?u64) !u64 {
    var seen: std.AutoHashMapUnmanaged(u64, void) = .empty;
    defer seen.deinit(alloc);
    var frontier: std.ArrayList(u64) = .empty;
    defer frontier.deinit(alloc);
    var next: std.ArrayList(u64) = .empty;
    defer next.deinit(alloc);

    try seen.put(alloc, 0, {});
    try frontier.append(alloc, 0);
    var round: usize = 0;
    while (frontier.items.len > 0 and round != presses) : (round += 1) {
        next.clearRetainingCapacity();
        for (frontier.items) |value| for (buttons) |button| {
            const v = press(button, value) catch |err| switch (err) {
                error.Overflow => if (max_value != null) continue else return err,
                else => return err,
            };
            if (max_value) |max| if (v > max) continue;
            if (!(try seen.getOrPut(alloc, v)).found_existing) try next.append(alloc, v);
        };
        std.mem.swap(std.ArrayList(u64), &frontier, &next);
    }

    var total: u64 = 0;
    var keys = seen.keyIterator();
    while (keys.next()) |k| total += k.*;
    return total;
}

pub fn solve1(input: T) !u64 {
    return sumReachable(input, 3, null);
}

pub fn solve2(input: T) !u64 {
    return sumReachable(input, null, 9999);
}

test "example" {
    const parsed = try parse("[9] [*9] [/2] [1->9] [oct] [bksp]");
    try std.testing.expectEqual(@as(u64, 4268), try solve1(parsed));
    try std.testing.expectEqual(@as(u64, 35332647), try solve2(parsed));
}

test "buttons" {
    try std.testing.expectEqual(@as(u64, 33), try press(.{ .append = "3" }, 3));
    try std.testing.expectEqual(@as(u64, 1353), try press(.{ .mul = 11 }, 123));
    try std.testing.expectEqual(@as(u64, 16), try press(.{ .div = 7 }, 118));
    try std.testing.expectEqual(@as(u64, 808), try press(.{ .replace = .{ .from = "1", .to = "8" } }, 101));
    try std.testing.expectEqual(@as(u64, 8), try press(.{ .replace = .{ .from = "0", .to = "8" } }, 0));
    try std.testing.expectEqual(@as(u64, 173), try press(.oct, 123));
    try std.testing.expectEqual(@as(u64, 2), try press(.bksp, 26));
}
