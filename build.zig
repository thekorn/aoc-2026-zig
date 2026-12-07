const std = @import("std");
const aozig = @import("aozig");

pub fn build(b: *std.Build) !void {
    const dep = b.dependency("aozig", .{});
    try aozig.defaultBuild(b, .{
        .default_year = 2026,
        .binary_name = "aoc",
        .runtime_dependency = dep,
        .test_runner = .{ .path = b.path("test_runner.zig"), .mode = .simple },
    });

    const day7_visual = b.addExecutable(.{
        .name = "day7_visual",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/2026/day7_visual.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
            .imports = &.{.{ .name = "aozig", .module = dep.module("aozig") }},
        }),
    });
    b.installArtifact(day7_visual);
    const run_visual = b.addRunArtifact(day7_visual);
    run_visual.addPassthruArgs();
    b.step("day7-visual", "Write day7.html, a page plotting the day 7 locations").dependOn(&run_visual.step);
}
