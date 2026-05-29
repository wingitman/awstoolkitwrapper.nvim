local M = {}

local state = {
  config = {},
}

local defaults = {
  aws = "aws",
  sam = "sam",
  terminal = {
    split = "botright split",
    height = 15,
  },
  invoke_payload = "event.json",
  download_dir = "aws-lambdas",
}

local function merge_config(config)
  state.config = vim.tbl_deep_extend("force", defaults, config or {})
end

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "AWS Toolkit Wrapper" })
end

local function executable_or_warn(binary)
  if vim.fn.executable(binary) == 1 then
    return true
  end

  notify(("Executable not found: %s"):format(binary), vim.log.levels.ERROR)
  return false
end

local function shellescape(value)
  return vim.fn.shellescape(tostring(value))
end

local function executable(name)
  return shellescape(state.config[name])
end

local function is_windows()
  return vim.loop.os_uname().sysname:match("Windows") ~= nil
end

local function join_command(parts)
  return table.concat(parts, " ")
end

local function run_in_terminal(command)
  local term = state.config.terminal or defaults.terminal
  vim.cmd(term.split)

  if term.height and tonumber(term.height) then
    vim.cmd("resize " .. tonumber(term.height))
  end

  vim.fn.termopen(command)
  vim.cmd("startinsert")
end

local function print_file_command(path)
  if is_windows() then
    return "type " .. shellescape(path)
  end

  return "cat " .. shellescape(path)
end

local function prompt(label, default)
  return vim.fn.input(label, default or "")
end

local function list_aws_profiles()
  local profiles = {}
  local output = vim.fn.systemlist({ state.config.aws, "configure", "list-profiles" })

  if vim.v.shell_error ~= 0 then
    return profiles
  end

  for _, profile in ipairs(output) do
    if profile ~= "" then
      table.insert(profiles, profile)
    end
  end

  return profiles
end

local function choose_profile(callback)
  if not executable_or_warn(state.config.aws) then
    return
  end

  local profiles = list_aws_profiles()
  table.insert(profiles, 1, "default")

  vim.ui.select(profiles, { prompt = "AWS profile" }, function(choice)
    if choice then
      callback(choice)
    end
  end)
end

local function choose_region(callback)
  local current = vim.env.AWS_REGION or vim.env.AWS_DEFAULT_REGION or "us-east-1"
  local region = prompt("AWS region: ", current)

  if region ~= "" then
    callback(region)
  end
end

local function choose_lambda(callback)
  if not executable_or_warn(state.config.aws) then
    return
  end

  choose_region(function(region)
    choose_profile(function(profile)
      local output = vim.fn.systemlist({
        state.config.aws,
        "lambda",
        "list-functions",
        "--profile",
        profile,
        "--region",
        region,
        "--query",
        "Functions[].FunctionName",
        "--output",
        "text",
      })

      if vim.v.shell_error ~= 0 then
        notify(table.concat(output, "\n"), vim.log.levels.ERROR)
        return
      end

      local functions = {}
      for _, line in ipairs(output) do
        for name in line:gmatch("%S+") do
          table.insert(functions, name)
        end
      end

      if #functions == 0 then
        notify("No Lambda functions found", vim.log.levels.WARN)
        return
      end

      vim.ui.select(functions, { prompt = "Lambda function" }, function(function_name)
        if function_name then
          callback({ function_name = function_name, region = region, profile = profile })
        end
      end)
    end)
  end)
end

function M.configure_profile()
  if executable_or_warn(state.config.aws) then
    run_in_terminal(join_command({ executable("aws"), "configure" }))
  end
end

function M.sso_login()
  if not executable_or_warn(state.config.aws) then
    return
  end

  choose_profile(function(profile)
    run_in_terminal(join_command({ executable("aws"), "sso", "login", "--profile", shellescape(profile) }))
  end)
end

function M.list_lambdas()
  if not executable_or_warn(state.config.aws) then
    return
  end

  choose_region(function(region)
    choose_profile(function(profile)
      run_in_terminal(join_command({
        executable("aws"),
        "lambda",
        "list-functions",
        "--profile",
        shellescape(profile),
        "--region",
        shellescape(region),
        "--query",
        shellescape("Functions[].{Name:FunctionName,Runtime:Runtime,Updated:LastModified}"),
        "--output",
        "table",
      }))
    end)
  end)
end

function M.invoke_lambda()
  choose_lambda(function(selection)
    local payload = prompt("Payload file: ", state.config.invoke_payload)
    if payload == "" then
      return
    end

    local output = vim.fn.tempname() .. ".json"
    run_in_terminal(join_command({
      executable("aws"),
      "lambda",
      "invoke",
      "--function-name",
      shellescape(selection.function_name),
      "--profile",
      shellescape(selection.profile),
      "--region",
      shellescape(selection.region),
      "--payload",
      shellescape("fileb://" .. payload),
      shellescape(output),
      "&&",
      print_file_command(output),
    }))
  end)
end

function M.download_lambda()
  choose_lambda(function(selection)
    local target_dir = prompt("Download directory: ", state.config.download_dir .. "/" .. selection.function_name)
    if target_dir == "" then
      return
    end

    vim.fn.mkdir(target_dir, "p")

    local output = vim.fn.systemlist({
      state.config.aws,
      "lambda",
      "get-function",
      "--function-name",
      selection.function_name,
      "--profile",
      selection.profile,
      "--region",
      selection.region,
      "--query",
      "Code.Location",
      "--output",
      "text",
    })

    if vim.v.shell_error ~= 0 then
      notify(table.concat(output, "\n"), vim.log.levels.ERROR)
      return
    end

    local url = output[1]
    local zip_path = target_dir .. "/" .. selection.function_name .. ".zip"
    vim.fn.writefile({ url }, target_dir .. "/code-url.txt")

    if vim.fn.executable("curl") == 1 then
      run_in_terminal(join_command({ "curl", "-L", "-o", shellescape(zip_path), shellescape(url) }))
      return
    end

    if is_windows() and vim.fn.executable("powershell") == 1 then
      run_in_terminal(join_command({
        "powershell",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        shellescape(("Invoke-WebRequest -Uri %q -OutFile %q"):format(url, zip_path)),
      }))
      return
    end

    notify("Saved signed download URL, but curl or PowerShell is required to fetch the zip", vim.log.levels.WARN)
  end)
end

function M.sam_build()
  if executable_or_warn(state.config.sam) then
    run_in_terminal(join_command({ executable("sam"), "build" }))
  end
end

function M.sam_deploy()
  if executable_or_warn(state.config.sam) then
    run_in_terminal(join_command({ executable("sam"), "deploy", "--guided" }))
  end
end

function M.upload_lambda_zip()
  if not executable_or_warn(state.config.aws) then
    return
  end

  choose_lambda(function(selection)
    local zip = prompt("Zip file: ", "function.zip")
    if zip == "" then
      return
    end

    run_in_terminal(join_command({
      executable("aws"),
      "lambda",
      "update-function-code",
      "--function-name",
      shellescape(selection.function_name),
      "--profile",
      shellescape(selection.profile),
      "--region",
      shellescape(selection.region),
      "--zip-file",
      shellescape("fileb://" .. zip),
    }))
  end)
end

function M.setup(config)
  merge_config(config)

  vim.api.nvim_create_user_command("AwsToolkitConfigure", M.configure_profile, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitSsoLogin", M.sso_login, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitListLambdas", M.list_lambdas, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitInvokeLambda", M.invoke_lambda, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitDownloadLambda", M.download_lambda, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitUploadLambdaZip", M.upload_lambda_zip, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitSamBuild", M.sam_build, { force = true })
  vim.api.nvim_create_user_command("AwsToolkitSamDeploy", M.sam_deploy, { force = true })
end

merge_config({})

return M
