local M = {}

M.defaults = {
	port = 27121,
	host = "127.0.0.1",
	timeout = 10000, -- ms
	compile_cmd = {
		cpp = { "g++", "-std=c++23", "-O2", "-DDEBUG", "-DCPH" },
		python = {}, -- skip compile
		java = { "javac" },
		rust = { "rustc", "-O" },
	},
	run_cmd = {
		cpp = function(bin_path)
			return { bin_path }
		end,
		python = function(src_path)
			return { "python3", src_path }
		end,
		java = function(_, class_name)
			return { "java", class_name }
		end,
		rust = function(bin_path)
			return { bin_path }
		end,
	},
	ui = {
		split_position = "bottom",
		split_size = 0.4,
		max_detail_lines = 20,
	},
	auto_open = true, -- auto open source file when problem received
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
}

M.config = vim.tbl_deep_extend("force", {}, M.defaults)

function M.setup(opts)
	M.config = vim.tbl_deep_extend("force", M.defaults, opts or {})
end

return M
