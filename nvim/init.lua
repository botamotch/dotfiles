-- Common ======================================================================
vim.opt.clipboard = "unnamedplus"
vim.opt.whichwrap = "b,s,[,],<,>"
vim.opt.backspace = "indent,eol,start"
vim.opt.ambiwidth = "single"
vim.opt.wildmenu = true
vim.opt.cmdheight = 1
vim.opt.laststatus = 2
vim.opt.showcmd = true
vim.opt.hlsearch = true
vim.opt.hidden = true
vim.opt.backup = true
vim.opt.backupdir = os.getenv("HOME") .. '/.vim/backup'
vim.opt.winblend = 8
vim.opt.pumblend = 8
vim.opt.termguicolors = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.expandtab = true
vim.opt.autoindent = true
vim.opt.smartindent = true
-- vim.opt.scroll = 2
vim.opt.number = true
vim.opt.wrap = false
vim.opt.nrformats = "bin,hex"
vim.opt.swapfile = false
vim.opt.formatoptions:remove('t')
vim.opt.formatoptions:append('mM')
vim.opt.updatetime = 500
vim.opt.signcolumn = 'yes'
vim.opt.splitright = true
vim.opt.splitbelow = true

vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWinEnter' }, {
  pattern = { "*.sql" },
  callback = function() vim.opt.expandtab = true end
})
vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWinEnter' }, {
  pattern = { "*.go", "*.gd" , "*.dialogue" },
  callback = function() vim.opt.expandtab = false end
})
vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWinEnter' }, {
  pattern = { "*.ts", "*.tsx", "*.vue", "*.lua", "*.dart" },
  command = 'set shiftwidth=2',
})
-- vim.api.nvim_create_autocmd({'FileType'}, {
--   pattern = {"typescript", "vue"},
--   command = 'set shiftwidth=2',
-- })
vim.api.nvim_create_autocmd({ 'TermOpen' }, {
  pattern = '*',
  command = 'startinsert',
})
-- vim.cmd 'autocmd FileType vue syntax sync fromstart'
-- vim.cmd 'autocmd TermOpen * startinsert'
-- function! s:init_fern() abort
--   set nonumber
--   nmap <buffer> <C-h> <Plug>(fern-action-hidden:toggle)
-- endfunction

-- augroup fern-custom
--   autocmd! *
--   autocmd FileType fern call s:init_fern()
-- augroup END
-- ]]

local init_fern = function()
  vim.opt.number = false
  vim.api.nvim_buf_set_keymap(0, 'n', '<C-h>', '<Plug>(fern-action-hidden:toggle)', {})
  vim.api.nvim_buf_set_keymap(0, 'n', '<C-CR>', '<Plug>(fern-action-cd:cursor)', {})
end
local fern_id = vim.api.nvim_create_augroup('fern-custom', {})
vim.api.nvim_create_autocmd({ 'FileType' }, {
  pattern = 'fern',
  callback = init_fern,
  group = fern_id,
})

-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- Make sure to setup `mapleader` and `maplocalleader` before
-- loading lazy.nvim so that mappings are correct.
-- This is also a good place to setup other settings (vim.opt)
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- Obsidian のノート一覧: ブックマークを先頭に固定し、以降は更新が新しい順
local function obsidian_note_list(dir)
  local notes, seen = {}, {}
  local function add(path)
    if not seen[path] then
      seen[path] = true
      table.insert(notes, path)
    end
  end

  local function add_bookmarks(items)
    for _, item in ipairs(items or {}) do
      if item.type == 'group' then
        add_bookmarks(item.items)
      elseif item.type == 'file' and item.path:match('%.md$') and vim.uv.fs_stat(dir .. '/' .. item.path) then
        add(item.path)
      end
    end
  end
  local file = io.open(dir .. '/.obsidian/bookmarks.json', 'r')
  if file then
    local ok, data = pcall(vim.json.decode, file:read('*a'))
    file:close()
    if ok then add_bookmarks(data.items) end
  end

  local pinned = #notes

  local rg = vim.system({ 'rg', '--files', '--sortr=modified', '--glob', '*.md' }, { cwd = dir, text = true }):wait()
  for path in (rg.stdout or ''):gmatch('[^\n]+') do add(path) end
  return notes, pinned
end

local function obsidian_notes()
  local dir = tostring(Obsidian.dir)
  local notes, pinned = obsidian_note_list(dir)
  -- nbsp より前は fzf-lua がアイコンとして扱い、開くときのパスに含めない
  local nbsp = require('fzf-lua.utils').nbsp
  for i, path in ipairs(notes) do
    notes[i] = (i <= pinned and '🔖' or '  ') .. nbsp .. path
  end
  require('fzf-lua').fzf_exec(notes, {
    cwd = dir,
    prompt = Obsidian.workspace.name .. '> ',
    previewer = 'bat',
    actions = require('fzf-lua.config').globals.actions.files,
    fzf_opts = { ['--tiebreak'] = 'index' },
  })
end

-- Obsidian のデイリーノート一覧: 明日から過去1週間。
-- `:Obsidian dailies` と違い fzf 側でプレビューするので、tmux のポップアップで開ける
local function obsidian_dailies()
  local daily = require('obsidian.daily')
  -- os.date('%A') はロケールによって日本語になるので、英語名を持っておく
  local weekdays = { 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday' }
  local entries = {}
  for offset = 1, -7, -1 do
    local time = os.time() + offset * 86400
    local path = tostring(daily.daily_note_path(time))
    local label = os.date('%Y-%m-%d ', time) .. string.format('%-9s', weekdays[tonumber(os.date('%w', time)) + 1])
    if offset == 1 then label = label .. ' @tomorrow'
    elseif offset == 0 then label = label .. ' @today'
    elseif offset == -1 then label = label .. ' @yesterday'
    end
    if not vim.uv.fs_stat(path) then label = label .. ' -> create' end
    -- タブ区切りで「時刻・パス・表示名」。一覧に出すのは表示名だけ
    table.insert(entries, table.concat({ time, path, label }, '\t'))
  end

  require('fzf-lua').fzf_exec(entries, {
    prompt = 'dailies> ',
    -- 先頭は明日なので、最初のカーソルは2行目の今日に置く
    keymap = { fzf = { load = 'pos(2)' } },
    preview = "if [ -f {2} ]; then bat --color=always --style=numbers -- {2}; else echo 'Select to create this daily note.'; fi",
    fzf_opts = { ['--delimiter'] = '\t', ['--with-nth'] = '3', ['--no-multi'] = true },
    actions = {
      ['default'] = function(selected)
        if not selected or not selected[1] then return end
        local note = daily.daily({ date = tonumber(selected[1]:match('^%d+')) })
        if not note:exists() then note:write() end
        note:open()
      end,
    },
  })
end

-- ~/Downloads の画像を新しい順に選び、添付フォルダに入れてリンクを挿入する (magick があれば縮小)
-- (iPad から KDE Connect で送ったスクリーンショット用。元のファイルは残す)
local function obsidian_paste_download()
  if vim.bo.filetype ~= 'markdown' or not vim.bo.modifiable then
    vim.notify('Markdown のノートを開いてから実行してください', vim.log.levels.WARN)
    return
  end

  local dir = vim.fn.expand('~/Downloads')
  local extensions = { png = true, jpg = true, jpeg = true, gif = true, webp = true, heic = true }
  local images = {}
  for name, kind in vim.fs.dir(dir) do
    local ext = name:match('%.([^.]+)$')
    if kind == 'file' and ext and extensions[ext:lower()] then
      local path = dir .. '/' .. name
      table.insert(images, { name = name, path = path, mtime = vim.uv.fs_stat(path).mtime.sec })
    end
  end
  if #images == 0 then
    vim.notify(dir .. ' に画像がありません', vim.log.levels.WARN)
    return
  end
  table.sort(images, function(a, b) return a.mtime > b.mtime end)

  local entries = {}
  for i, image in ipairs(images) do
    table.insert(entries, i .. '\t' .. os.date('%Y-%m-%d %H:%M  ', image.mtime) .. image.name)
  end

  local function paste(image)
    local ext = image.name:match('%.([^.]+)$'):lower()
    local has_magick = vim.fn.executable('magick') == 1
    if ext == 'heic' then
      if not has_magick then
        vim.notify('HEIC の取り込みには magick が必要です', vim.log.levels.WARN)
        return
      end
      ext = 'jpg'
    end
    local folder = tostring(Obsidian.dir) .. '/' .. Obsidian.opts.attachments.folder
    vim.fn.mkdir(folder, 'p')
    local base = 'Pasted image ' .. os.date('%Y%m%d%H%M%S')
    local name, n = base .. '.' .. ext, 1
    while vim.uv.fs_stat(folder .. '/' .. name) do
      n = n + 1
      name = base .. ' ' .. n .. '.' .. ext
    end

    local dest = folder .. '/' .. name
    local result
    if ext == 'gif' or not has_magick then -- アニメーションや magick がない場合はそのままコピー
      result = vim.system({ 'cp', '--', image.path, dest }, { text = true }):wait()
    else -- 長辺が 1280px より大きいときだけ縮小し、位置情報などのメタデータは消す
      result = vim.system({ 'magick', image.path, '-auto-orient', '-resize', '1280x1280>', '-strip', dest }, { text = true }):wait()
    end
    if result.code ~= 0 then
      vim.notify('画像を取り込めませんでした: ' .. (result.stderr or ''), vim.log.levels.ERROR)
      return
    end
    vim.api.nvim_put({ '![[' .. name .. ']]' }, 'c', true, true)
  end

  require('fzf-lua').fzf_exec(entries, {
    prompt = 'downloads> ',
    fzf_opts = { ['--delimiter'] = '\t', ['--with-nth'] = '2..', ['--no-multi'] = true },
    actions = {
      ['default'] = function(selected)
        if not selected or not selected[1] then return end
        paste(images[tonumber(selected[1]:match('^%d+'))])
      end,
    },
  })
end

-- Setup lazy.nvim
require("lazy").setup({
  spec = {
    'neovim/nvim-lspconfig',
    { "nvim-tree/nvim-web-devicons", lazy = true },
    'akinsho/bufferline.nvim',
    'lewis6991/gitsigns.nvim',
    'nvim-lualine/lualine.nvim',
    'windwp/nvim-autopairs',
    'nvim-lua/plenary.nvim',
    -- 'akinsho/flutter-tools.nvim',
    'ibhagwan/fzf-lua',
    'lambdalisue/fern.vim',
    'rapan931/lasterisk.nvim',
    { 'nvim-treesitter/nvim-treesitter', lazy = false, build = ':TSUpdate' },
    'machakann/vim-sandwich',
    'folke/zen-mode.nvim',
    -- 'nvimdev/lspsaga.nvim',
    -- 'simrat39/symbols-outline.nvim',
    -- 'brenoprata10/nvim-highlight-colors',
    -- "princejoogie/tailwind-highlight.nvim",
    -- "L3MON4D3/LuaSnip",
    -- 'vim-denops/denops.vim',
    -- "github/copilot.vim",

    {
      'obsidian-nvim/obsidian.nvim',
      version = '*',
      lazy = false,
      -- 保管庫がないマシンでは読み込まない
      cond = vim.fn.isdirectory(vim.fn.expand('~/Documents/Obsidian/Diary')) == 1,
      opts = function()
        -- 前回のワークスペース名を保存するファイル (マシンごと)
        local state = vim.fn.stdpath('state') .. '/obsidian-workspace'
        local last = vim.fn.filereadable(state) == 1 and vim.fn.readfile(state)[1]

        -- このマシンにある保管庫だけを登録し、前回のものを先頭にする
        local workspaces = {}
        for _, ws in ipairs({
          {
            name = 'diary',
            path = '~/Documents/Obsidian/Diary',
            -- デイリーノートの設定はアプリ側 (.obsidian/daily-notes.json) と揃える
            overrides = {
              daily_notes = {
                folder = '00_デイリーノート',
                date_format = 'YYYY-MM-DD',
                template = 'daily',
                default_tags = {},
                workdays_only = false, -- 昨日・明日で土日を飛ばさない
              },
              templates = { folder = '90_templates' },
              attachments = { folder = '99_attachment' }, -- アプリ側と同じ
            },
          },
          { name = 'kohakudo', path = '~/Documents/Obsidian/kohakudo' },
        }) do
          if vim.fn.isdirectory(vim.fn.expand(ws.path)) == 1 then
            table.insert(workspaces, ws.name == last and 1 or #workspaces + 1, ws)
          end
        end

        return {
          legacy_commands = false,
          workspaces = workspaces,
          callbacks = {
            post_set_workspace = function(ws)
              if ws.name ~= '.obsidian.wiki' then -- ヘルプは記録しない
                vim.fn.writefile({ ws.name }, state)
              end
            end,
          },
          picker = { name = 'fzf-lua' },
          -- 保存時に frontmatter を書き足さない
          frontmatter = { enabled = false },
          -- 新規ノートのファイル名はアプリと同じくタイトルにする
          note_id_func = function(title)
            return title or require('obsidian.builtin').zettel_id()
          end,
          -- conceallevel を変えないので装飾表示は使わない
          ui = { enable = false },
        }
      end,
      config = function(_, opts)
        require('obsidian').setup(opts)

        -- プレビュー付きの一覧 (dailies など) は tmux のポップアップだとプレビューが出ないので、
        -- そのときだけ --tmux を外して Neovim 内に開く
        local picker = require('obsidian.picker.fzf')
        local select = picker.select
        picker.select = function(values, select_opts, on_choice)
          if select_opts and select_opts.preview_item then
            local fzf = require('fzf-lua')
            local exec = fzf.fzf_exec
            fzf.fzf_exec = function(entries, exec_opts)
              fzf.fzf_exec = exec
              exec_opts.fzf_opts['--tmux'] = false
              return exec(entries, exec_opts)
            end
          end
          return select(values, select_opts, on_choice)
        end
      end,
      keys = {
        { '<leader>oo', obsidian_notes },
        { '<leader>og', '<cmd>Obsidian search<CR>' },
        { '<leader>on', '<cmd>Obsidian new<CR>' },
        { '<leader>od', obsidian_dailies },
        { '<leader>op', obsidian_paste_download },
        { '<leader>ob', '<cmd>Obsidian backlinks<CR>' },
        { '<leader>oa', '<cmd>Obsidian open<CR>' },
        { '<leader>or', '<cmd>Obsidian rename<CR>' },
        { '<leader>ow', '<cmd>Obsidian workspace<CR>' },
      },
    },

    {
      "hrsh7th/nvim-cmp",
      lazy = true,
      dependencies = {
        "hrsh7th/cmp-nvim-lsp",
        "hrsh7th/cmp-buffer",
        "hrsh7th/cmp-path",
        "hrsh7th/cmp-cmdline",
        -- "hrsh7th/vim-vsnip",
      },
    },

    -- colorscheme
    -- 'cocopon/iceberg.vim',
    -- 'nanotech/jellybeans.vim',
    -- 'sainnhe/everforest',
    -- 'rebelot/kanagawa.nvim',
    -- 'ellisonleao/gruvbox.nvim',
    -- 'folke/tokyonight.nvim',
    -- 'tiagovla/tokyodark.nvim',
    -- 'sainnhe/sonokai',
    -- 'svrana/neosolarized.nvim',
    -- 'tjdevries/colorbuddy.nvim',
    -- 'nordtheme/vim',
    'catppuccin/nvim',
  },
  -- automatically check for plugin updates
  checker = { enabled = false },
})

-- Key map =====================================================================
vim.g.mapleader = " "
-- vim.api.nvim_set_keymap('n', '<leader><leader>', ':<C-u>cd %:h<CR>', {noremap = true})
-- vim.keymap.set('n', '<leader><leader>', ':<C-u>cd %:h<CR>')
-- local zenn_mode_wrap = ""
-- zenn_mode_wrap = vim.opt.wrap:get()
vim.keymap.set('n', '<leader><leader>', function()
  require('zen-mode').toggle({ window = { width = 160 }})
end)
vim.keymap.set('n', '<leader>w', ':<C-u>w<CR>')
vim.keymap.set('n', '<leader>q', ':<C-u>bd<CR>')
vim.keymap.set('n', '<C-l>', ':<C-u>BufferLineCycleNext<CR>')
vim.keymap.set('n', '<C-h>', ':<C-u>BufferLineCyclePrev<CR>')
vim.keymap.set('n', '<A-l>', ':<C-u>BufferLineMoveNext<CR>')
vim.keymap.set('n', '<A-h>', ':<C-u>BufferLineMovePrev<CR>')

vim.keymap.set('n', 'j', 'gj')
vim.keymap.set('n', 'k', 'gk')
-- vim.keymap.set('n', '$', 'g$')
-- vim.keymap.set('n', '0', 'g0')
vim.keymap.set('n', 'Y', 'y$')
vim.keymap.set('n', 'x', '"_x')
vim.keymap.set('n', 'X', '"_X')
vim.keymap.set('v', 'x', '"_x')
-- vim.keymap.set('n', 'd', '"_d')
-- vim.keymap.set('v', 'd', '"_d')
-- vim.keymap.set('n', 'dd', '"_dd')
-- vim.keymap.set('n', 'D', '"_D')
vim.keymap.set('n', 'U', '<c-r>')
-- vim.keymap.set('n', 'M', '%')
-- vim.keymap.set('v', 'y', 'mzy`z')
-- vim.keymap.set('n', 'p', ']p`]')
-- vim.keymap.set('n', 'P', ']P`]')
-- vim.keymap.set('n', 'd<cr>', ':<C-u>vert Gdiffsplit<cr>')

vim.keymap.set('n', '<C-W>+', ':<C-u>resize +5<CR>', { silent = true })
vim.keymap.set('n', '<C-W>-', ':<C-u>resize -5<CR>', { silent = true })
vim.keymap.set('n', '<C-W>>', ':<C-u>vertical resize +10<CR>', { silent = true })
vim.keymap.set('n', '<C-W><', ':<C-u>vertical resize -10<CR>', { silent = true })
vim.keymap.set('i', 'jj', '<ESC>')
vim.keymap.set('n', '<ESC><ESC>', ':nohlsearch<CR>')
-- vim.keymap.set('t', '<ESC>', '<C-\\><C-n>')
vim.keymap.set('t', '<C-W>j', '<CMD>wincmd j<CR>')
vim.keymap.set('t', '<C-W>k', '<CMD>wincmd k<CR>')
vim.keymap.set('t', '<C-W>h', '<CMD>wincmd h<CR>')
vim.keymap.set('t', '<C-W>l', '<CMD>wincmd l<CR>')
vim.keymap.set('t', '<C-W>:', '<C-\\><C-n>:<C-u>')

vim.keymap.set('n', '<leader>DD', ':<C-u>diffthis<CR>')
-- vim.keymap.set('n', '<leader>DO', ':<C-u>bufdo diffoff<CR>')
-- 'ibhagwan/fzf-lua' ----------------------------------------------------------
local fzf = require('fzf')
vim.keymap.set('n', '<leader>e', fzf.files)
vim.keymap.set('n', '<leader>g', fzf.git_status)
vim.keymap.set('n', '<leader>b', fzf.buffers)
vim.keymap.set('n', '<leader>p', fzf.grep)
vim.keymap.set('n', '<leader>/', fzf.blines)
vim.keymap.set('n', '<leader>n', fzf.nb_picker)

vim.keymap.set('n', '<leader>r', "<cmd>FzfLua lsp_references<CR>")
vim.keymap.set('n', '<leader>d', "<cmd>FzfLua lsp_definitions<CR>")
vim.keymap.set('n', '<leader>D', "<cmd>FzfLua lsp_declarations<CR>")
vim.keymap.set('n', '<leader>i', "<cmd>FzfLua lsp_implementations<CR>")
vim.keymap.set('n', '<leader>s', "<cmd>FzfLua lsp_document_symbols<CR>")
vim.keymap.set('n', '<leader>t', "<cmd>FzfLua lsp_typedefs<CR>")
vim.keymap.set('n', '<leader>a', "<cmd>FzfLua lsp_code_actions<CR>")
vim.keymap.set('n', '<leader>l', "<cmd>FzfLua lsp_document_diagnostics<CR>")
vim.keymap.set('n', '<leader>L', "<cmd>FzfLua lsp_workspace_diagnostics<CR>")
-- vim.keymap.set("n", "<leader>o", "<cmd>Lspsaga outline<CR>")
-- vim.keymap.set("n", "<leader>o", "<cmd>SymbolsOutline<CR>")

vim.keymap.set('n', ']g', '<cmd>Gitsigns next_hunk<CR>')
vim.keymap.set('n', '[g', '<cmd>Gitsigns prev_hunk<CR>')
vim.keymap.set('n', 'gp', '<cmd>Gitsigns preview_hunk<CR>')
vim.keymap.set('n', 'gh', '<cmd>Gitsigns stage_hunk<CR>')
vim.keymap.set('n', 'gu', '<cmd>Gitsigns undo_stage_hunk<CR>')
vim.keymap.set('n', 'gb', '<cmd>Gitsigns toggle_current_line_blame<CR>')

-- 'lambdalisue/fern.vim' ------------------------------------------------------
vim.keymap.set('n', '<C-\\>', ':<C-u>Fern . -drawer -toggle -width=50<CR>')
-- 'rapan931/lasterisk.nvim' ---------------------------------------------------
vim.keymap.set('n', '*', function() require("lasterisk").search() end)
vim.keymap.set('n', 'g*', function() require("lasterisk").search({ is_whole = false }) end)
vim.keymap.set('x', 'g*', function() require("lasterisk").search({ is_whole = false }) end)

-- colorscheme -----------------------------------------------------------------
-- vim.g.everforest_enable_italic = 0
-- vim.g.everforest_disable_italic_comment = 1
-- require('neosolarized').setup()
require('catppuccin').setup({
  -- flavour = "frappe",
  flavour = "macchiato",
  -- flavour = "mocha",
  transparent_background = true,
  -- no_italic = true,
  -- no_bold = true,
  -- no_underline = true,
})
-- require("tokyonight").setup({
--   transparent = true,
--   style = "storm",
-- })
vim.cmd [[
" autocmd ColorScheme * highlight Normal ctermbg=none guibg=none
autocmd ColorScheme * highlight NonText ctermbg=none guibg=none
autocmd ColorScheme * highlight LineNr ctermbg=none guibg=none
autocmd ColorScheme * highlight Folded ctermbg=none guibg=none
autocmd ColorScheme * highlight EndOfBuffer ctermbg=none guibg=none
autocmd ColorScheme * highlight link FloatBorder NormalFloat
autocmd ColorScheme * highlight Search guifg=#222240 guibg=#77A0E0

" colorscheme iceberg
" colorscheme nord
" colorscheme neosolarized
" colorscheme everforest
" colorscheme kanagawa
" colorscheme kanagawa-dragon
" colorscheme tokyonight
colorscheme catppuccin-nvim

highlight Comment guifg=#868fB9

highlight LspReferenceText  ctermbg=8 guibg=#305090
highlight LspReferenceRead  ctermbg=8 guibg=#305090
highlight LspReferenceWrite ctermbg=8 guibg=#305090

highlight link LspFloatWinNormal NormalFloat
highlight link FloatBorder NormalFloat

highlight FzfLuaNormal guibg=#383850
highlight FzfLuaBorder guibg=#383850 gui=bold

highlight GitsignsCurrentLineBlame guifg=#BBBBBB guibg=none
]]

-- LspAttach
-- (1) Keymap
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(args)
    local opts = { noremap = true, silent = true, buffer = args.buf }
    vim.keymap.set('n', 'gf', '<cmd>lua vim.lsp.buf.format {async=true}<CR>', opts)

    vim.keymap.set('n', 'K', function()
      vim.lsp.buf.hover({ border = 'single', separator = true, max_height = 25, max_width = 120 })
    end, opts)
    vim.keymap.set('n', 'gr', '<cmd>lua vim.lsp.buf.references()<CR>', opts)
    vim.keymap.set('n', 'gd', '<cmd>lua vim.lsp.buf.definition()<CR>', opts)
    vim.keymap.set('n', 'gD', '<cmd>lua vim.lsp.buf.declaration()<CR>', opts)
    vim.keymap.set('n', 'gi', '<cmd>lua vim.lsp.buf.implementation()<CR>', opts)
    vim.keymap.set('n', 'gt', '<cmd>lua vim.lsp.buf.type_definition()<CR>', opts)
    vim.keymap.set('n', 'ga', '<cmd>lua vim.lsp.buf.code_action()<CR>', opts)
    vim.keymap.set('n', 'gn', '<cmd>lua vim.lsp.buf.rename()<CR>', opts)

    vim.keymap.set('n', 'ge', '<cmd>lua vim.diagnostic.open_float({border = "single"})<CR>', opts)
    vim.keymap.set('n', ']e', '<cmd>lua vim.diagnostic.goto_next()<CR>', opts)
    vim.keymap.set('n', '[e', '<cmd>lua vim.diagnostic.goto_prev()<CR>', opts)
  end,
})

-- vim.api.nvim_create_autocmd('LspAttach', {
--   callback = function(args)
--     local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
--     -- Enable auto-completion. Note: Use CTRL-Y to select an item. |complete_CTRL-Y|
--     if client:supports_method('textDocument/completion') then
--       -- Optional: trigger autocompletion on EVERY keypress. May be slow!
--       -- local chars = {}; for i = 32, 126 do table.insert(chars, string.char(i)) end
--       -- client.server_capabilities.completionProvider.triggerCharacters = chars
--       vim.lsp.completion.enable(true, client.id, args.buf, {autotrigger = true})
--     end
--   end
-- })

-- (2) Highlight Reference
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client:supports_method('textDocument/documentHighlight') then
      return
    end
    vim.cmd [[
    augroup lsp_document_highlight
      autocmd! * <buffer>
      autocmd CursorHold,CursorHoldI <buffer> lua vim.lsp.buf.document_highlight()
      autocmd CursorMoved,CursorMovedI <buffer> lua vim.lsp.buf.clear_references()
    augroup END
    ]]
  end,
})

vim.lsp.enable('gopls')
vim.lsp.enable('rust_analyzer')
vim.lsp.enable('lua_ls')
vim.lsp.enable('denols')
vim.lsp.enable('ts_ls')
vim.lsp.enable('eslint')

-- =============================================================================
-- setup plugins
-- =============================================================================
-- require("lspsaga").setup({
--   lightbulb = {
--     enable = false,
--   },
--   symbol_in_winbar = {
--     enable = false,
--   },
--   outline = {
--     -- layout = 'float',
--     -- max_height = 0.85,
--     win_width = 60,
--     -- win_position = 'left',
--   },
-- })
-- require("symbols-outline").setup()
require('gitsigns').setup()
require("nvim-autopairs").setup({})
require('lualine').setup({
  options = {
    theme = 'iceberg_dark',
    -- theme = 'jellybeans',
  },
})
require("zen-mode").setup()
-- require('nvim-highlight-colors').setup({
--   enable_tailwind = true
-- })
-- require("copilot").setup()

require 'fzf-lua'.setup({'border-fused',
  fzf_opts = { ["--tmux"] = "center,90%,85%", ["--border"] = "sharp" },
  winopts = {
    height  = 0.95,
    width   = 0.90,
    border  = 'single',
    preview = {
      default = 'bat',
    },
  },
  lsp = {
    jump1 = false,
  },
  actions = {
    files = {
      -- 複数選択時もquickfixではなく全部バッファで開く
      ["default"] = require('fzf-lua').actions.file_edit,
    },
  },
})

require("bufferline").setup({
  options = {
    diagnostics = 'nvim_lsp',
    show_buffer_close_icons = false,
    show_close_icon = false,
    diagnostics_indicator = function(count, level, diagnostics_dict, context)
      local icon = level:match("error") and " " or " "
      return " " .. icon .. count
    end,
    name_formatter = function(buf)
      local nb_title = fzf.nb_get_title(buf.path)
      return nb_title or buf.name
    end
  },
})

-- nvim-treesitter (main branch, Neovim 0.12+)
-- Parser install: :TSInstall all
require('nvim-treesitter').setup()
vim.api.nvim_create_autocmd('FileType', {
  pattern = '*',
  callback = function()
    local ft = vim.bo.filetype
    if ft == '' or ft == 'help' then return end
    pcall(vim.treesitter.start)
  end,
})

-- 'hrsh7th/nvim-cmp'
local cmp = require("cmp")
cmp.setup({
  window = {
    completion = cmp.config.window.bordered({ border = 'single' }),
    documentation = cmp.config.window.bordered({ border = 'single' }),
  },
  -- snippet = {
  --   expand = function(args)
  --     vim.fn["vsnip#anonymous"](args.body)
  --   end,
  -- },
  sources = {
    { name = "nvim_lsp" },
    -- { name = "vsnip" },
    { name = "buffer" },
    { name = "path" },
  },
  mapping = cmp.mapping.preset.insert({
    ['<C-n>'] = cmp.mapping.select_next_item(),
    ['<C-p>'] = cmp.mapping.select_prev_item(),
    ['<C-f>'] = cmp.mapping.scroll_docs(4),
    ['<C-b>'] = cmp.mapping.scroll_docs(-4),
    ['<C-l>'] = cmp.mapping.complete(),
    ['<C-e>'] = cmp.mapping.abort(),
    ['<CR>'] = cmp.mapping.confirm { select = true },
  }),
  experimental = {
    ghost_text = true,
  },
})
cmp.setup.cmdline('/', {
  mapping = cmp.mapping.preset.cmdline(),
  window = {
    completion = cmp.config.window.bordered({ border = 'none' }),
  },
  sources = {
    { name = 'buffer' }
  }
})
cmp.setup.cmdline(":", {
  mapping = cmp.mapping.preset.cmdline(),
  window = {
    completion = cmp.config.window.bordered({ border = 'none' }),
  },
  sources = {
    { name = "path" },
    { name = "cmdline" },
  },
})
