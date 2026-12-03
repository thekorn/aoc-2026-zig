const std = @import("std");
const aozig = @import("aozig");

pub var alloc: std.mem.Allocator = std.heap.page_allocator;

const T = aozig.grid.Grid(bool);

pub fn parse(input: []const u8) !T {
    return T.parse(alloc, input, struct {
        fn convert(_: usize, _: usize, ch: u8) bool {
            return ch == '#';
        }
    }.convert);
}

pub fn solve1(input: T) !usize {
    var total: usize = 0;
    for (0..input.height) |y| {
        for (0..input.width) |x1| {
            if (!input.get(y, x1)) continue;
            for (x1 + 1..input.width) |x2| {
                if (!input.get(y, x2)) continue;
                const d = x2 - x1;
                if (y + d < input.height and input.get(y + d, x1) and input.get(y + d, x2)) total += 1;
            }
        }
    }
    return total;
}

fn isTree(g: T, row: isize, col: isize) bool {
    if (row < 0 or col < 0 or row >= g.height or col >= g.width) return false;
    return g.get(@intCast(row), @intCast(col));
}

pub fn solve2(input: T) !usize {
    var trees: std.ArrayList([2]isize) = .empty;
    defer trees.deinit(alloc);
    var it = input.iter();
    while (it.next()) |cell| {
        if (cell.value) try trees.append(alloc, .{ @intCast(cell.coord.row), @intCast(cell.coord.col) });
    }

    var total: usize = 0;
    for (trees.items, 0..) |p, i| {
        for (trees.items[i + 1 ..]) |q| {
            const dr = q[0] - p[0];
            const dc = q[1] - p[1];
            if (dc <= 0) continue;
            if (isTree(input, q[0] + dc, q[1] - dr) and isTree(input, p[0] + dc, p[1] - dr)) total += 1;
        }
    }
    return total;
}

fn expectSquares(expected: usize, map: []const u8) !void {
    try std.testing.expectEqual(expected, try solve1(try parse(map)));
}

fn expectRotatedSquares(expected: usize, map: []const u8) !void {
    try std.testing.expectEqual(expected, try solve2(try parse(map)));
}

test "part 2: one square" {
    try expectRotatedSquares(1,
        \\#...#
        \\.....
        \\.....
        \\.....
        \\#...#
    );
    try expectRotatedSquares(1,
        \\.#...
        \\....#
        \\.....
        \\#....
        \\...#.
    );
    try expectRotatedSquares(1,
        \\..#..
        \\.....
        \\#...#
        \\.....
        \\..#..
    );
    try expectRotatedSquares(1,
        \\....#..
        \\.......
        \\#......
        \\.......
        \\......#
        \\.......
        \\..#....
    );
}

test "part 2: six squares" {
    try expectRotatedSquares(6,
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
        \\.......
        \\.......
        \\#..#..#
    );
    try expectRotatedSquares(6,
        \\..#....
        \\....#..
        \\.#....#
        \\...#...
        \\#....#.
        \\..#....
        \\....#..
    );
}

test "part 2: five squares" {
    try expectRotatedSquares(5,
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    );
}

test "part 2: 196 squares" {
    try expectRotatedSquares(196,
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
    );
}

test "one square" {
    try expectSquares(1,
        \\#...#
        \\.....
        \\.....
        \\.....
        \\#...#
    );
    try expectSquares(1,
        \\.#..#
        \\.....
        \\.....
        \\.#..#
        \\.....
    );
    try expectSquares(1,
        \\.....
        \\.....
        \\.##..
        \\.##..
        \\.....
    );
    try expectSquares(1,
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    );
}

test "two squares" {
    try expectSquares(2,
        \\#..#
        \\.##.
        \\.##.
        \\#..#
    );
    try expectSquares(2,
        \\#...#
        \\.....
        \\..#.#
        \\.....
        \\#.#.#
    );
    try expectSquares(2,
        \\#...#..
        \\.......
        \\..#...#
        \\.......
        \\#...#..
        \\.......
        \\..#...#
    );
    try expectSquares(2,
        \\.##..
        \\.##.#
        \\.....
        \\#.##.
        \\..##.
    );
}

test "five squares" {
    try expectSquares(5,
        \\#.#.#
        \\.....
        \\#.#.#
        \\.....
        \\#.#.#
    );
}

test "thirty squares" {
    try expectSquares(30,
        \\#####
        \\#####
        \\#####
        \\#####
        \\#####
    );
}
