-- Git in the buffer: who last changed the cursor's line, dimmed at its end,
-- and the lines changed since the last commit coloured in the number
-- column (numhl), not as signs: no extra column, nothing shifts when the
-- first change appears. Also the source of lualine's +/~/- counts.
return {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
        local gs = require("gitsigns")
        gs.setup({
            signcolumn = false,
            numhl = true,
            current_line_blame = true,
            current_line_blame_opts = {
                virt_text_pos = "eol",
                -- Wait until the cursor rests, so moving through a file
                -- doesn't flicker a blame on every line it crosses.
                delay = 500,
            },
            current_line_blame_formatter = "    <author>, <author_time:%R> · <summary>",
            on_attach = function(bufnr)
                local function map(lhs, rhs, desc)
                    vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
                end
                map("]h", function() gs.nav_hunk("next") end, "Next change")
                map("[h", function() gs.nav_hunk("prev") end, "Previous change")
                map("<leader>gp", gs.preview_hunk, "Preview change")
                map("<leader>gr", gs.reset_hunk, "Undo change")
                map("<leader>gb", gs.toggle_current_line_blame, "Toggle line blame")
            end,
        })
    end,
}
