# cph.nvim

A Neovim plugin for competitive programming. It receives problems from your browser, saves test cases, runs your code, and shows results — all inside Neovim.

## Features

- HTTP server (port 27121) receives problems from Competitive Companion
- Compile & run C++ / Python / Java / Rust against test cases
- Interactive split-window TUI with diff-style output
- Manual test case input (add / edit / delete)
- `.prob` JSON files compatible with VSCode CPH
- Zero dependencies — uses only `vim.*` API

## File Structure

```text
cph.nvim/
├── lua/cph/
│   ├── init.lua        # Plugin entry — commands & keymaps
│   ├── config.lua      # Default configuration & setup()
│   ├── server.lua      # HTTP server (receives problems)
│   ├── executor.lua    # Compile & run test cases
│   ├── parser.lua      # .prob file read/write
│   ├── ui.lua          # Split-window TUI
│   └── utils.lua       # Helpers & output comparison
├── plugin/
│   └── cph.lua         # VimLeavePre cleanup
├── README.md
└── README.zh.md
```

## Installation

This is a local plugin — clone or download it, then point lazy.nvim to the directory. Change `dir` to wherever you placed the plugin on your system.

```lua
{
  dir = "/path/to/cph.nvim",  -- change to your plugin path
  lazy = false,               -- load immediately
  config = function()
    require("cph").setup()
  end,
}
```

## Quick Start

1. Install the [Competitive Companion](https://github.com/jmerle/competitive-companion) browser extension
2. In the extension settings, set the port to `27121`
3. Open Neovim — the CPH server starts automatically
4. Browse to a problem page (Codeforces, AtCoder, Kattis, etc.) and click the Competitive Companion icon
5. Write your solution, then press `<leader>ct` (or `:CPHRun`) to test

## Commands

| Command | Description |
|---|---|
| `:CPHRun` | Compile and run test cases for the current file |
| `:CPHShow` | Show last test results (toggle — closes if already open) |
| `:CPHNewcase` | Create a new test case manually (no .prob file needed) |
| `:CPHHelp` | Show usage guide (floating window) |
| `:CPHStart` | Start the HTTP server |
| `:CPHStop` | Stop the HTTP server |

## Keymaps

### Global

| Key | Action |
|---|---|
| `<leader>ct` | Run test cases |
| `<leader>cs` | Show last results (toggle) |

### TUI Window

| Key | Action |
|---|---|
| `j` / `k` | Navigate up / down |
| `Enter` / `l` | Expand / collapse test detail |
| `r` | Re-run all tests |
| `a` | Expand / collapse all |
| `n` | Add a new test case |
| `e` | Edit selected test case |
| `d` | Delete selected test case |
| `1`-`9` | Jump to test case N |
| `q` / `Esc` | Close TUI |

### Manual Input Buffers

| Key | Action |
|---|---|
| `Ctrl+S` | Confirm (save) |
| `Ctrl+Q` / `Esc` | Cancel (discard) |

## Configuration

```lua
require("cph").setup({
  port = 27121,
  host = "127.0.0.1",
  timeout = 10000,        -- ms per test case
  auto_open = true,       -- open source file when problem received

  compile_cmd = {
    cpp    = { "g++", "-std=c++23", "-O2", "-DDEBUG", "-DCPH" },
    python = {},           -- interpreted, no compile step
    java   = { "javac" },
    rust   = { "rustc", "-O" },
  },

  run_cmd = {
    cpp    = function(bin)  return { bin } end,
    python = function(src)  return { "python3", src } end,
    java   = function(_, cls) return { "java", cls } end,
    rust   = function(bin)  return { bin } end,
  },

  ui = {
    split_position = "bottom",  -- "bottom" or "right"
    split_size     = 0.4,       -- fraction of editor height/width
    max_detail_lines = 20,      -- max lines per test detail
  },

  template = {
    cpp = [[
#include <bits/stdc++.h>
using namespace std;
#define int long long
#define endl '\n'
#define all(v) (v).begin(), (v).end()

void solve() {

}

signed main() {
    cin.tie(0)->sync_with_stdio(0);
    cout << fixed << setprecision(2);

    int tt = 1;
    cin >> tt;
    while (tt--) {
        solve();
        cout << endl;
    }
}
]],
  },
})
```

## How It Works

1. **Receive**: Competitive Companion sends a POST request with problem JSON to `localhost:27121`
2. **Store**: Test cases are saved as `.prob` files in `.cph/` next to your source file
   - Example: `~/code/1A.cpp` → `~/code/.cph/.1A.prob`
3. **Run**: `:CPHRun` compiles your code, runs each test case, and compares output
4. **Display**: Results appear in a split-window TUI showing pass/fail with diff highlighting

## Supported Sites

Codeforces, AtCoder, Kattis — and any site supported by Competitive Companion.

## Requirements

- Neovim 0.10+ (for `vim.system`)
- C++: `g++` | Python: `python3` | Java: `javac` + `java` | Rust: `rustc`

## License

MIT
