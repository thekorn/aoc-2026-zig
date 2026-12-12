const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const Op = enum { add, sub_from };
const Cond = enum { always, less, greater };

const Instr = struct {
    op: Op,
    x: i64,
    cond: Cond = .always,
    y: i64 = 0,
};

const T = []const Instr;

pub fn parse(input: []const u8) !T {
    var program: std.ArrayList(Instr) = .empty;
    var lines = std.mem.tokenizeAny(u8, input, "\r\n");
    while (lines.next()) |line| {
        var instr: Instr = undefined;
        var rest = line;
        if (std.mem.indexOf(u8, line, " if acc ")) |i| {
            const cond = line[i + " if acc ".len ..];
            instr.cond = switch (cond[0]) {
                '<' => .less,
                '>' => .greater,
                else => return error.BadCondition,
            };
            instr.y = try std.fmt.parseInt(i64, cond[2..], 10);
            rest = line[0..i];
        } else instr.cond = .always;

        const expr = if (std.mem.startsWith(u8, rest, "acc = ")) rest["acc = ".len..] else return error.BadInstruction;
        if (std.mem.startsWith(u8, expr, "acc + ")) {
            instr.op = .add;
            instr.x = try std.fmt.parseInt(i64, expr["acc + ".len..], 10);
        } else if (std.mem.endsWith(u8, expr, " - acc")) {
            instr.op = .sub_from;
            instr.x = try std.fmt.parseInt(i64, expr[0 .. expr.len - " - acc".len], 10);
        } else return error.BadInstruction;
        try program.append(alloc, instr);
    }
    return program.toOwnedSlice(alloc);
}

fn run(program: T, start: i64) i64 {
    var acc = start;
    for (program) |in| {
        const take = switch (in.cond) {
            .always => true,
            .less => acc < in.y,
            .greater => acc > in.y,
        };
        if (!take) continue;
        acc = switch (in.op) {
            .add => acc + in.x,
            .sub_from => in.x - acc,
        };
    }
    return acc;
}

pub fn solve1(input: T) !i64 {
    return run(input, 2026);
}

const Range = struct { lo: i64, hi: i64 };

fn lessThan(_: void, a: Range, b: Range) bool {
    return a.lo < b.lo;
}

fn clip(out: *std.ArrayList(Range), r: Range, bounds: Range) !void {
    const lo = @max(r.lo, bounds.lo);
    const hi = @min(r.hi, bounds.hi);
    if (lo <= hi) try out.append(alloc, .{ .lo = lo, .hi = hi });
}

fn preimage(program: T, target: i64) ![]Range {
    const min = std.math.minInt(i64);
    const max = std.math.maxInt(i64);
    var set: std.ArrayList(Range) = .empty;
    try set.append(alloc, .{ .lo = target, .hi = target });
    var next: std.ArrayList(Range) = .empty;
    defer next.deinit(alloc);

    var i = program.len;
    while (i > 0) {
        i -= 1;
        const in = program[i];
        const taken: Range, const skipped: ?Range = switch (in.cond) {
            .always => .{ .{ .lo = min, .hi = max }, null },
            .less => .{ .{ .lo = min, .hi = in.y - 1 }, .{ .lo = in.y, .hi = max } },
            .greater => .{ .{ .lo = in.y + 1, .hi = max }, .{ .lo = min, .hi = in.y } },
        };
        next.clearRetainingCapacity();
        for (set.items) |r| {
            const before: Range = switch (in.op) {
                .add => .{ .lo = r.lo - in.x, .hi = r.hi - in.x },
                .sub_from => .{ .lo = in.x - r.hi, .hi = in.x - r.lo },
            };
            try clip(&next, before, taken);
            if (skipped) |s| try clip(&next, r, s);
        }
        std.mem.sort(Range, next.items, {}, lessThan);
        set.clearRetainingCapacity();
        for (next.items) |r| {
            if (set.items.len > 0 and set.items[set.items.len - 1].hi >= r.lo - 1) {
                const last = &set.items[set.items.len - 1];
                last.hi = @max(last.hi, r.hi);
            } else try set.append(alloc, r);
        }
    }
    return set.toOwnedSlice(alloc);
}

pub fn solve2(input: T) !u64 {
    const ranges = try preimage(input, 2026);
    defer alloc.free(ranges);
    var count: u64 = 0;
    for (ranges) |r| count += @intCast(r.hi - r.lo + 1);
    return count;
}

test "example" {
    const input =
        \\acc = acc + 48 if acc < 460
        \\acc = 1538 - acc
        \\acc = 2109 - acc if acc > 1055
        \\acc = acc + 513
        \\acc = acc + -8 if acc > 1554
        \\acc = 3937 - acc
        \\acc = 4773 - acc if acc > 2385
        \\acc = acc + 1 if acc > 2380
        \\acc = 4765 - acc if acc < 2382
        \\acc = acc + -1 if acc < 2384
        \\acc = 4769 - acc if acc < 2385
        \\acc = acc + -359
    ;
    const parsed = try parse(input);
    try std.testing.expectEqual(@as(i64, 3545), try solve1(parsed));
    try std.testing.expectEqual(@as(u64, 40), try solve2(parsed));
}
