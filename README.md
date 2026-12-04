# Advent of Code 2026 in Zig

My solutions for [Advent of Code 2026](https://adventofcode.com/2026), written in Zig and built with [aozig](https://github.com/thekorn/aozig), which discovers days, fetches puzzle inputs, and runs and times the solutions.

## Requirements

- Zig 0.17.1 or newer
- Optionally [devenv](https://devenv.sh), which provides the right Zig version: run `devenv shell`

## Setup

Puzzle inputs are downloaded automatically the first time a day is built. Put your Advent of Code session cookie in a `.token` file in the project root:

```sh
echo "<your session cookie>" > .token
```

`.token` and the downloaded inputs (`src/*/*.txt`) are ignored by Git.

## Usage

```sh
zig build run              # run all days
zig build run -Dday=1      # build and run only day 1
zig build run -- 1         # run day 1 from the full build
zig build run -- bench 20  # benchmark all days (default 10 runs)
zig build run -- heap      # find the smallest heap each day needs
zig build test             # run the tests of all days
zig build test -Dday=1     # run the tests of day 1
zig build -Dnew=2          # create src/2026/day2.zig from the template
devenv test                # check the Zig version, spell check with codebook, run all tests
```

Spell checking uses [codebook](https://github.com/blopker/codebook): run `codebook-lsp lint .`, and add project words with `codebook-lsp add <word>` (stored in `codebook.toml`).

Pass `-Dyear=<year>` to target another year's directory under `src/`.

## Layout

```
src/
  2026/
    day1.zig   # solution: parse, solve1, solve2, tests
    day1.txt   # puzzle input (fetched, not committed)
```

Each `dayN.zig` exports `parse(input)`, which turns the raw input into a value, and `solve1` and `solve2`, which take that value and return the answers. A `pub var alloc` in the day file receives the runner's allocator.
