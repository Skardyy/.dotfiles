-- a small lazy loading layer on top of vim.pack.
--
-- a plugin file returns one spec or a list of specs:
--
--   {
--     "owner/repo",                  (or a full git url)
--     version = "v1.2.0",            (a git ref, or a range when it contains * ^ ~ < >)
--     build   = "make",              (a :command, a shell command or a function, runs after install and update)
--     config  = function() end,      (runs right after the plugin loads)
--     lazy    = true,                (load right after the ui appears)
--   }

---@class pack
local M = {}

--- a plugin spec, as a plugin file returns it.
---@class pack.Spec
---@field [1] string        "owner/repo", or a full git url
---@field version? string   git ref, or a semver range
---@field build? pack.Build
---@field config? fun()
---@field lazy? boolean

--- a :command, a shell command, or a function.
---@alias pack.Build string|fun()

---@class pack.Plugin
---@field spec pack.Spec   what the plugin file returned
---@field name string      repo name
---@field src string       git url
---@field loaded boolean   config has run
---@field added boolean    the plugin is on the runtimepath
local Plugin = {}
Plugin.__index = Plugin

--- data of a pack changed event.
---@class pack.PackChangedData
---@field kind "install"|"update"|"delete"
---@field spec { name: string }
---@field path string       the plugin folder
---@field active boolean

---@type pack.Plugin[]
local plugins = {}

---@type table<string, string>  name -> folder, for plugins changed before they were registered
local changed = {}

---@type table<string, boolean>
local SPEC_FIELDS = { version = true, build = true, config = true, lazy = true }

---@param msg string
---@param level? integer  a vim.log.levels value, default warn
local function notify(msg, level)
  vim.notify("pack: " .. msg, level or vim.log.levels.WARN)
end

--- runs fn and reports an error instead of throwing it.
---@param label string  what is running, used in the error message
---@param fn fun()
---@return boolean ok
local function run(label, fn)
  local ok, err = xpcall(fn, debug.traceback)
  if not ok then notify(("%s failed\n%s"):format(label, err), vim.log.levels.ERROR) end
  return ok
end

--- expands "owner/repo" to a github url, a full url is returned unchanged.
---@param src string
---@return string url
local function github_url(src)
  if src:find("://", 1, true) or src:find("^git@") then return src end
  return "https://github.com/" .. src
end

--- turns a range like "2.*" into a version range, any other value is returned unchanged.
---@param v string|nil  version field of a spec
---@return string|vim.VersionRange|nil
local function resolve_version(v)
  -- git forbids * ^ ~ in ref names, so they only appear in ranges
  if type(v) == "string" and v:find("[%*%^~<>]") then
    return vim.version.range(v)
  end
  return v
end

--- finds the plugin with this git url.
---@param src string
---@return pack.Plugin?
local function find_by_src(src)
  for _, p in ipairs(plugins) do
    if p.src == src then return p end
  end
end

--- finds the plugin with this repo name, like "telescope.nvim".
---@param name string
---@return pack.Plugin?
local function find_by_name(name)
  for _, p in ipairs(plugins) do
    if p.name == name then return p end
  end
end

--- builds a plugin from a spec.
---@param spec string|pack.Spec
---@return pack.Plugin
function Plugin.new(spec)
  if type(spec) == "string" then spec = { spec } end
  local src = github_url(spec[1])
  ---@type string
  local name = src:gsub("/+$", ""):gsub("%.git$", ""):match("[^/]+$")
  ---@type pack.Plugin
  return setmetatable({
    spec = spec,
    name = name,
    src = src,
    loaded = false,
    added = false,
  }, Plugin)
end

--- appends a spec to the plugin list and returns its plugin.
--- a repo that is already listed warns and returns the existing plugin.
--- unknown spec fields warn.
---@param spec string|pack.Spec
---@return pack.Plugin
local function add_plugin(spec)
  local p = Plugin.new(spec)
  local existing = find_by_src(p.src)
  if existing then
    notify(("%s is listed twice, ignoring the second one"):format(p.spec[1]))
    return existing
  end

  for k in pairs(p.spec) do
    if type(k) == "string" and not SPEC_FIELDS[k] then
      notify(("%s: unknown field `%s` (ignored)"):format(p.spec[1], k))
    end
  end

  plugins[#plugins + 1] = p
  return p
end

--- adds the plugins a plugin file returned: one spec, a list of specs, or nothing.
---@param ret pack.Spec|pack.Spec[]|nil
local function import(ret)
  if type(ret) ~= "table" then return end
  if type(ret[1]) == "string" then ret = { ret } end
  ---@cast ret pack.Spec[]
  for _, spec in ipairs(ret) do add_plugin(spec) end
end

--- clones the plugins that are missing, without loading them.
---@param list pack.Plugin[]
local function install(list)
  ---@type vim.pack.Spec[]
  local specs = {}
  for _, p in ipairs(list) do
    specs[#specs + 1] = { src = p.src, name = p.name, version = resolve_version(p.spec.version) }
  end
  -- one call clones everything in parallel,
  -- the empty load function stops vim.pack from loading every plugin itself
  local ok, err = pcall(vim.pack.add, specs, { load = function() end, confirm = false })
  if not ok then notify(tostring(err), vim.log.levels.ERROR) end
end

--- fires the very lazy user event once, right after the ui is up.
local function setup_very_lazy()
  local fired = false
  local function fire()
    if fired then return end
    fired = true
    vim.schedule(function()
      vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
    end)
  end
  if vim.v.vim_did_enter == 1 then return fire() end
  vim.api.nvim_create_autocmd("UIEnter", { once = true, callback = fire })
  -- a headless nvim never gets a ui, so fire after startup instead
  vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    callback = function()
      if #vim.api.nvim_list_uis() == 0 then fire() end
    end
  })
end

--- adds the plugin to the runtimepath and sources its plugin files, once.
function Plugin:packadd()
  if self.added then return end
  self.added = true
  local ok, err = pcall(vim.cmd.packadd, self.name)
  if not ok then notify(("packadd %s failed: %s"):format(self.name, err)) end
end

--- runs the build step: a :command, a shell command, or a function.
---@param path string  the plugin folder, the working directory of a shell command
function Plugin:run_build(path)
  local build = self.spec.build
  if not build then return end
  -- the build can use the plugin's own commands and modules
  self:packadd()
  run("build of " .. self.name, function()
    if type(build) == "function" then
      build()
    elseif build:sub(1, 1) == ":" then
      vim.cmd(build:sub(2))
    else
      local res = vim.system({ "sh", "-c", build }, { cwd = path }):wait()
      if res.code ~= 0 then error(res.stderr ~= "" and res.stderr or ("exit code " .. res.code)) end
    end
  end)
end

--- adds the plugin to the runtimepath and runs its config, once.
function Plugin:load_sync()
  if self.loaded then return end
  -- set first, a config that loads a plugin calling back into this one would loop
  self.loaded = true
  self:packadd()
  local config = self.spec.config
  if config then run("config of " .. self.name, config) end
end

--- loads the plugin now, or after the ui appears when its spec says lazy.
function Plugin:load()
  if not self.spec.lazy then return self:load_sync() end
  vim.api.nvim_create_autocmd("User", {
    pattern = "VeryLazy",
    once = true,
    callback = function() self:load_sync() end,
  })
end

--- runs the build step of a plugin that was installed or updated.
---@param ev { data: pack.PackChangedData }
local function on_pack_changed(ev)
  local d = ev.data
  if d.kind ~= "install" and d.kind ~= "update" then return end
  local p = find_by_name(d.spec.name)
  if p then
    p:run_build(d.path)
  else
    -- not registered yet, load builds it once it is
    changed[d.spec.name] = d.path
  end
end

--- registers, installs and loads the plugins of these files.
--- plugins without lazy load first, in list order.
---@param mods string[]  module names of plugin files
function M.load_files(mods)
  for _, m in ipairs(mods) do import(require(m)) end

  vim.api.nvim_create_autocmd("PackChanged", { callback = on_pack_changed })
  install(plugins)

  setup_very_lazy()
  for _, p in ipairs(plugins) do
    if not p.spec.lazy then p:load() end
  end
  for _, p in ipairs(plugins) do
    if p.spec.lazy then p:load() end
  end
end

--- registers, installs and loads one plugin right now.
---@param spec string|pack.Spec  "owner/repo", or a spec table
function M.load(spec)
  if type(spec) == "string" then spec = { spec } end
  local p = find_by_src(github_url(spec[1]))
  if not p then
    p = add_plugin(spec)

    -- vim.pack clones every plugin of the lockfile on its first add,
    -- so this one may have been installed before its build was known
    local path = changed[p.name]
    if path then
      changed[p.name] = nil
      p:run_build(path)
    end

    install({ p })
  end
  p:load_sync()
end

return M
