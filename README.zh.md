# cph.nvim

一个用于竞赛编程的 Neovim 插件。从浏览器接收题目、保存测试用例、运行你的代码并显示结果 —— 全部在 Neovim 内完成。

## 功能特性

- HTTP 服务器（端口 27121）接收来自 Competitive Companion 的题目
- 编译并运行 C++ / Python / Java / Rust 的测试用例
- 交互式分屏 TUI，带有差异对比输出
- 手动测试用例输入（添加 / 编辑 / 删除）
- 与 VSCode CPH 兼容的 `.prob` JSON 文件
- 零依赖 —— 仅使用 `vim.*` API

## 文件结构

```text
cph.nvim/
├── lua/cph/
│   ├── init.lua        # 插件入口 —— 命令与快捷键
│   ├── config.lua      # 默认配置与 setup()
│   ├── server.lua      # HTTP 服务器（接收题目）
│   ├── executor.lua    # 编译与运行测试
│   ├── parser.lua      # .prob 文件读写
│   ├── ui.lua          # 分屏 TUI
│   └── utils.lua       # 工具函数与输出比较
├── plugin/
│   └── cph.lua         # VimLeavePre 自动清理
├── README.md
└── README.zh.md
```

## 安装

这是一个本地插件，使用 [lazy.nvim](https://github.com/folke/lazy.nvim) 加载。在配置中用 `dir` 指向插件文件夹的路径：

```lua
{
  dir = "/path/to/cph.nvim",  -- 改成你的插件路径
  lazy = false,               -- 立即加载
  config = function()
    require("cph").setup()
  end,
}
```

## 快速开始

1. 安装 [Competitive Companion](https://github.com/jmerle/competitive-companion) 浏览器扩展
2. 在扩展设置中将端口设为 `27121`
3. 打开 Neovim —— CPH 服务器会自动启动
4. 浏览题目页面（Codeforces、AtCoder、Kattis 等），点击 Competitive Companion 图标
5. 编写你的解答，然后按 `<leader>ct`（或执行 `:CPHRun`）运行测试

## 命令

| 命令 | 说明 |
|---|---|
| `:CPHRun` | 编译并运行当前文件的测试用例 |
| `:CPHShow` | 显示上次测试结果（切换 —— 已打开则关闭） |
| `:CPHNewcase` | 手动新建测试用例（无需 .prob 文件） |
| `:CPHHelp` | 显示使用指南（浮动窗口） |
| `:CPHStart` | 启动 HTTP 服务器 |
| `:CPHStop` | 停止 HTTP 服务器 |

## 快捷键

### 全局

| 按键 | 操作 |
|---|---|
| `<leader>ct` | 运行测试用例 |
| `<leader>cs` | 显示上次结果（切换） |

### TUI 窗口

| 按键 | 操作 |
|---|---|
| `j` / `k` | 上 / 下导航 |
| `Enter` / `l` | 展开 / 折叠测试详情 |
| `r` | 重新运行所有测试 |
| `a` | 展开 / 折叠全部 |
| `n` | 添加新测试用例 |
| `e` | 编辑选中的测试用例 |
| `d` | 删除选中的测试用例 |
| `1`-`9` | 跳转到第 N 个测试用例 |
| `q` / `Esc` | 关闭 TUI |

### 手动输入缓冲区

| 按键 | 操作 |
|---|---|
| `Ctrl+S` | 确认（保存） |
| `Ctrl+Q` / `Esc` | 取消（丢弃） |

## 配置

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

## 工作原理

1. **接收**：Competitive Companion 向 `localhost:27121` 发送包含题目 JSON 的 POST 请求
2. **存储**：测试用例以 `.prob` 文件保存在源文件旁边的 `.cph/` 目录中
   - 示例：`~/code/1A.cpp` → `~/code/.cph/.1A.prob`
3. **运行**：`:CPHRun` 编译你的代码，运行每个测试用例，并比较输出
4. **展示**：结果在分屏 TUI 中显示，展示通过/失败状态及差异高亮

## 支持的网站

Codeforces、AtCoder、Kattis —— 以及所有 Competitive Companion 支持的网站。

## 系统要求

- Neovim 0.10+（需要 `vim.system`）
- C++：`g++` | Python：`python3` | Java：`javac` + `java` | Rust：`rustc`

## 许可证

MIT
