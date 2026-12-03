local fs = vim.fs

-- Overrides roslyn.nvim's config (lsp/roslyn.lua). A list like `cmd` replaces
-- the plugin's rather than merging, so start from the plugin's own cmd to keep
-- its flags (e.g. --daemon-mode) and only append the Roslynator extensions.
local plugin_lsp = vim.iter(vim.api.nvim_get_runtime_file('lsp/roslyn.lua', true)):find(function(path)
  return path:find('roslyn.nvim', 1, true) ~= nil
end)
local cmd = vim.deepcopy(dofile(plugin_lsp).cmd)

-- Roslynator's analyzers run on every edit and slow the server down, so they
-- are off for now. Set to true to load them again.
local use_roslynator = false

-- Load Roslynator's analyzers/refactorings as roslyn analyzer extensions.
-- ROSLYNATOR_DIR is exported by the nushell installer (install/cmds/roslynator.nu),
-- which copies only the extracted .dll files into it.
local roslynator_dir = vim.env.ROSLYNATOR_DIR
if use_roslynator and roslynator_dir and vim.fn.isdirectory(roslynator_dir) == 1 then
  for name in fs.dir(roslynator_dir) do
    if vim.endswith(name, '.dll') then
      table.insert(cmd, '--extension')
      table.insert(cmd, fs.joinpath(roslynator_dir, name))
    end
  end
end

return {
  cmd = cmd,
  settings = {
    -- Only analyze open files rather than the whole solution. Big perf win on
    -- large solutions; trade-off is diagnostics for unopened files won't show
    -- until opened (a full build still catches everything).
    ['csharp|background_analysis'] = {
      dotnet_analyzer_diagnostics_scope = 'openFiles',
      dotnet_compiler_diagnostics_scope = 'openFiles',
    },
    ['csharp|inlay_hints'] = {
      csharp_enable_inlay_hints_for_implicit_object_creation = true,
      csharp_enable_inlay_hints_for_implicit_variable_types = true,
      csharp_enable_inlay_hints_for_lambda_parameter_types = true,
      csharp_enable_inlay_hints_for_types = true,
      dotnet_enable_inlay_hints_for_parameters = true,
      dotnet_enable_inlay_hints_for_literal_parameters = true,
      dotnet_enable_inlay_hints_for_indexer_parameters = true,
      dotnet_enable_inlay_hints_for_object_creation_parameters = true,
      dotnet_enable_inlay_hints_for_other_parameters = true,
      dotnet_suppress_inlay_hints_for_parameters_that_differ_only_by_suffix = true,
      dotnet_suppress_inlay_hints_for_parameters_that_match_argument_name = true,
      dotnet_suppress_inlay_hints_for_parameters_that_match_method_intent = true,
    },
    -- Reference counts, plus Run Test / Debug Test above tests
    ['csharp|code_lens'] = {
      dotnet_enable_references_code_lens = true,
      dotnet_enable_tests_code_lens = true,
    },
  },
}
