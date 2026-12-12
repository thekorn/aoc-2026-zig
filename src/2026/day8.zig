const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Params = struct {
    seed: []const u8,
    start: usize,
    len: usize,
};

const T = Params;

fn field(lines: *std.mem.TokenIterator(u8, .any), label: []const u8) ![]const u8 {
    const line = lines.next() orelse return error.MissingLine;
    if (!std.mem.startsWith(u8, line, label)) return error.BadLine;
    return std.mem.trim(u8, line[label.len..], " ");
}

pub fn parse(input: []const u8) !T {
    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    return .{
        .seed = try field(&lines, "Seed:"),
        .start = try std.fmt.parseInt(usize, try field(&lines, "Password start:"), 10),
        .len = try std.fmt.parseInt(usize, try field(&lines, "Password length:"), 10),
    };
}

fn lenAfter(seed_len: u64, n: u64) u64 {
    return seed_len + n * (n + 1) / 2;
}

fn letterAt(seed: []const u8, pos: u64) !u8 {
    var p = pos;
    while (p >= seed.len) {
        var n: u64 = std.math.sqrt(2 * (p - seed.len));
        while (n > 0 and lenAfter(seed.len, n - 1) > p) n -= 1;
        while (lenAfter(seed.len, n) <= p) n += 1;
        const src = 2 * n - 2 - (p - lenAfter(seed.len, n - 1));
        if (2 * n - 2 >= lenAfter(seed.len, n - 1)) return error.SeedTooShort;
        p = src;
    }
    return seed[p];
}

fn password(input: T, offset: u64) ![]const u8 {
    if (input.start == 0) return error.BadStart;
    const out = try alloc.alloc(u8, input.len);
    for (out, 0..) |*c, i| c.* = try letterAt(input.seed, offset + input.start - 1 + i);
    return out;
}

pub fn solve1(input: T) ![]const u8 {
    return password(input, 0);
}

pub fn solve2(input: T) ![]const u8 {
    return password(input, 100000000000000);
}

test "example" {
    const input =
        \\Seed: abcde
        \\Password start: 60
        \\Password length: 8
    ;
    const parsed = try parse(input);
    try std.testing.expectEqualStrings("dceacbed", try solve1(parsed));
    try std.testing.expectEqualStrings("abcdeacbedccaedebcaecdebcaaccdebc", try solve1(.{ .seed = "abcde", .start = 1, .len = 33 }));
    try std.testing.expectEqualStrings("edebcaac", try solve2(parsed));
}
