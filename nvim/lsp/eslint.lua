return {
  -- pull diagnostics を無効にする
  capabilities = vim.tbl_deep_extend("force",
    vim.lsp.protocol.make_client_capabilities(),
    { textDocument = { diagnostic = nil } }
  ),
}
