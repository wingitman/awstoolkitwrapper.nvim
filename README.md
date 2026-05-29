# awstoolkitwrapper.nvim

A small Neovim wrapper that brings the Lambda-focused parts of the AWS Toolkit for VS Code workflow into Neovim by driving the same AWS services through the AWS CLI and SAM CLI.

This does not embed the VS Code extension host. The AWS Toolkit extension is built against VS Code APIs, so running it directly inside Neovim is not practical. Instead, this plugin provides Neovim commands for the workflows you called out: authentication, Lambda invocation, Lambda code updates, and SAM deployment.

## Requirements

- Neovim 0.8+
- AWS CLI v2 on `PATH`
- SAM CLI on `PATH` for `sam` commands
- Configured AWS credentials, SSO, or IAM role access

## Installation

With lazy.nvim:

```lua
{
  "your-name/awstoolkitwrapper.nvim",
  config = function()
    require("awstoolkitwrapper").setup({
      invoke_payload = "event.json",
      download_dir = "aws-lambdas",
    })
  end,
}
```

With packer.nvim:

```lua
use({
  "your-name/awstoolkitwrapper.nvim",
  config = function()
    require("awstoolkitwrapper").setup()
  end,
})
```

For local development:

```lua
vim.opt.runtimepath:append("D:/Projects/awstoolkitwrapper-nvim")
require("awstoolkitwrapper").setup()
```

## Commands

| Command | What it does |
| --- | --- |
| `:AwsToolkitConfigure` | Opens `aws configure` in a Neovim terminal |
| `:AwsToolkitSsoLogin` | Prompts for a profile and runs `aws sso login` |
| `:AwsToolkitListLambdas` | Prompts for region/profile and lists Lambda functions |
| `:AwsToolkitInvokeLambda` | Selects a Lambda and invokes it with a payload file |
| `:AwsToolkitUploadLambdaZip` | Uploads a local zip with `update-function-code` |
| `:AwsToolkitDownloadLambda` | Downloads a Lambda deployment zip when `curl` or PowerShell is available |
| `:AwsToolkitSamBuild` | Runs `sam build` |
| `:AwsToolkitSamDeploy` | Runs `sam deploy --guided` |

## Configuration

```lua
require("awstoolkitwrapper").setup({
  aws = "aws",
  sam = "sam",
  invoke_payload = "event.json",
  download_dir = "aws-lambdas",
  terminal = {
    split = "botright split",
    height = 15,
  },
})
```

## Notes

- The plugin uses `vim.ui.select`, so it works with Telescope, dressing.nvim, or the built-in selector.
- Lambda listing and selection use AWS CLI profiles and regions instead of the VS Code Toolkit connection UI.
- Downloading Lambda source saves both the signed AWS download URL and a deployment zip. It uses `curl` first, then PowerShell on Windows.
- Uploading expects you to build the deployment zip first, or use SAM with `:AwsToolkitSamBuild` and `:AwsToolkitSamDeploy`.

## Why not run the VS Code extension directly?

The AWS Toolkit extension depends on VS Code-specific extension APIs, webviews, tree views, authentication providers, and debug adapters. Neovim does not provide that extension host. This wrapper maps the same core Lambda operations to Neovim-native commands backed by AWS-supported CLIs.
