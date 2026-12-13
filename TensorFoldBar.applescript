use AppleScript version "2.7"
use framework "Cocoa"
use scripting additions

property parent : class "NSObject"
property statusItem : missing value
property statusLine : missing value
property useOMLX : false
property omlxItem : missing value
property tensorFoldItem : missing value
property startItem : missing value
property pauseItem : missing value
property stopItem : missing value
property updateItem : missing value
property pollTimer : missing value
property worker : missing value
property logHandle : missing value
property phase : "Stopped"
property paused : false
property modelID : "mlx-community/Qwen3.5-2B-MLX-4bit"
property modelIndex : 1
property modelItem : missing value
property modelOptions : {}
property modelNames : {"Qwen3.5 2B · 4-bit", "Qwen3.8 27B · 4-bit", "Qwen3.8 Flash Next · 4-bit", "Qwen3.8 Flash Next · 6-bit", "GLM-5.3 Flash · 4-bit (experimental)", "Inkling 2 Mini · vision (experimental)", "Qwen4 35B-A3B · Uncensored oQ4e MTP"}
property modelRepos : {"mlx-community/Qwen3.5-2B-MLX-4bit", "TensorFold/Qwen3.8-27B-MLX-4bit", "TensorFold/Qwen3.8-Flash-Next-MLX-4bit-MTP", "TensorFold/Qwen3.8-Flash-Next-MLX-6bit-MTP", "TensorFold/GLM-5.3-Flash-MLX-4bit-MTP", "thinkingmachines/Inkling-2-Mini", "dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"}
-- The id each model is served under; `local-model` stays an alias for clients that name it.
property servedNames : {"qwen3.5-2b", "qwen3.8-27b", "qwen3.8-flash-next", "qwen3.8-flash-next", "glm-5.3-flash", "inkling-2-mini", "Qwen4-35B-A3B-Uncensored-oQ4e-mtp"}
-- Revisions pinned for a download; "" downloads the repository's main branch.
property modelRevisions : {"93760be4f1f69842a46bc13dbdc0f19e291392a3", "", "", "", "", "ed40e7da625f594fc9c4990f5f66be24873c22d7", "f1f7fcc257b43355cf668ef304d581fff9f9c10d"}
-- Inkling 2 Mini needs TensorFold built from its open pull requests (#4337 Metal with vision, #4124
-- reply parsing); the bundled runtime cannot load it. Relative to the home folder.
property inklingRuntime : "/GitHub/TensorFold-inkling/zig-out/native/bin/tensorfold-native"
property logPath : ""
property progressPath : ""
-- pgrep pattern of a download this app did not start (found running at launch); "" when none.
property adoptedPattern : ""
property adoptedIsEngine : false
property benchmarkTask : missing value
property benchmarkItem : missing value
property benchmarkResult : missing value
-- Model and context the running benchmark measures, e.g. "Qwen3.8 Flash Next · 6-bit, 64K".
property benchmarkLabel : ""
property benchmarkPath : ""
property benchmarkButtonTitle : "Run benchmark"
property benchmarkTokens : 64
property contextTokens : 65536
property outputLimit : 16384
property outputChoices : {1024, 2048, 4096, 8192, 16384, 32768, 65536}
property outputItem : missing value
property outputOptions : {}
property contextChoices : {4096, 8192, 16384, 32768, 65536, 131072, 262144, 524288, 1048576}
-- Longest context each entry of modelRepos declares (config.json max_position_embeddings).
property modelMaxContext : {262144, 262144, 262144, 262144, 1048576, 1048576, 1048576}
property contextItem : missing value
property contextOptions : {}
property restartPending : false
property tokenSizeItem : missing value
property tokenSizeOptions : {}
property prefillResult : missing value
property ttftResult : missing value

on run
 set logPath to ((current application's NSHomeDirectory()) as text) & "/Library/Logs/TensorFoldBar.log"
 set progressPath to ((current application's NSHomeDirectory()) as text) & "/Library/Logs/TensorFoldBar-download.txt"
 -- Append to an existing log: a download still running from an earlier launch writes to it too.
 if not ((current application's NSFileManager's defaultManager())'s fileExistsAtPath:logPath) as boolean then
  (current application's NSFileManager's defaultManager())'s createFileAtPath:logPath |contents|:(missing value) |attributes|:(missing value)
 end if
 set logHandle to current application's NSFileHandle's fileHandleForWritingAtPath:logPath
 logHandle's seekToEndOfFile()
 -- A fixed width sized for the longest title, with equal-width digits, keeps the item from
 -- resizing (and nudging its neighbours) each time the RAM reading or download percentage changes.
 set barFont to current application's NSFont's monospacedDigitSystemFontOfSize:0 weight:(current application's NSFontWeightRegular)
 set widestTitle to current application's NSString's stringWithString:"AI Toolbar Ⅱ 100% · 888.8 GB available"
 set titleSize to widestTitle's sizeWithAttributes:{NSFont:barFont}
 set statusItem to (current application's NSStatusBar's systemStatusBar())'s statusItemWithLength:((width of titleSize) + 16)
 (statusItem's button())'s setFont:barFont
 set mainMenu to (current application's NSMenu's alloc())'s initWithTitle:"AI Toolbar"
 mainMenu's setAutoenablesItems:false
 set statusLine to my addItem(mainMenu, "AI Toolbar — Stopped", "statusInfo:")
 set savedModel to (current application's NSUserDefaults's standardUserDefaults())'s stringForKey:"selectedModelRepo"
 if savedModel is not missing value then
  repeat with i from 1 to count of modelRepos
   if (savedModel as text) is item i of modelRepos then set modelIndex to i
  end repeat
 end if
 set modelID to item modelIndex of modelRepos
 set useOMLX to ((current application's NSUserDefaults's standardUserDefaults())'s boolForKey:"useOMLX") as boolean
 set modelItem to my addItem(mainMenu, "Model: " & item modelIndex of modelNames, "statusInfo:")
 set modelMenu to (current application's NSMenu's alloc())'s initWithTitle:"Model"
 set modelOptions to {}
 repeat with i from 1 to count of modelNames
  set modelOption to my addItem(modelMenu, item i of modelNames, "selectModel:")
  modelOption's setTag:i
  set end of modelOptions to modelOption
 end repeat
 modelItem's setSubmenu:modelMenu
 set omlxItem to my addItem(mainMenu, "oMLX", "selectEngine:")
 omlxItem's setTag:1
 set tensorFoldItem to my addItem(mainMenu, "TensorFold", "selectEngine:")
 tensorFoldItem's setTag:0
 set savedContext to (current application's NSUserDefaults's standardUserDefaults())'s integerForKey:"contextTokens"
 if (savedContext as integer) is in contextChoices then set contextTokens to savedContext as integer
 set savedOutput to (current application's NSUserDefaults's standardUserDefaults())'s integerForKey:"harnessOutputLimit"
 if (savedOutput as integer) is in outputChoices then set outputLimit to savedOutput as integer
 my fitContextToModel()
 my syncHarness()
 set contextItem to my addItem(mainMenu, "Context: " & my contextLabel(contextTokens), "statusInfo:")
 set contextMenu to (current application's NSMenu's alloc())'s initWithTitle:"Context"
 set contextOptions to {}
 repeat with choice in contextChoices
  set optionItem to my addItem(contextMenu, my contextLabel(choice as integer) & " tokens", "setContextTokens:")
  optionItem's setTag:(choice as integer)
  set end of contextOptions to optionItem
 end repeat
 contextItem's setSubmenu:contextMenu
 set outputItem to my addItem(mainMenu, "Harness reply limit", "statusInfo:")
 set outputMenu to (current application's NSMenu's alloc())'s initWithTitle:"Harness reply limit"
 set outputOptions to {}
 repeat with choice in outputChoices
  set optionItem to my addItem(outputMenu, (choice as text) & " tokens", "setOutputLimit:")
  optionItem's setTag:(choice as integer)
  set end of outputOptions to optionItem
 end repeat
 outputItem's setSubmenu:outputMenu
 mainMenu's addItem:(current application's NSMenuItem's separatorItem())
 set startItem to my addItem(mainMenu, "Start " & my engineName(), "startServer:")
 set pauseItem to my addItem(mainMenu, "Pause", "togglePause:")
 set stopItem to my addItem(mainMenu, "Stop and release RAM", "stopServer:")
 mainMenu's addItem:(current application's NSMenuItem's separatorItem())
 set benchmarkItem to my addItem(mainMenu, "Run benchmark", "runBenchmark:")
 set savedTokenCount to (current application's NSUserDefaults's standardUserDefaults())'s integerForKey:"benchmarkTokens"
 if (savedTokenCount as integer) is in {32, 64, 128, 256, 512, 1024, 2048, 4096} then set benchmarkTokens to savedTokenCount as integer
 set tokenSizeItem to my addItem(mainMenu, "Benchmark output tokens: " & benchmarkTokens, "statusInfo:")
 set tokenMenu to (current application's NSMenu's alloc())'s initWithTitle:"Output tokens"
 set tokenSizeOptions to {}
 repeat with tokenCount in {32, 64, 128, 256, 512, 1024, 2048, 4096}
  set optionItem to my addItem(tokenMenu, tokenCount as text, "setBenchmarkTokens:")
  optionItem's setTag:(tokenCount as integer)
  set end of tokenSizeOptions to optionItem
 end repeat
 tokenSizeItem's setSubmenu:tokenMenu
 set benchmarkResult to my addItem(mainMenu, "Benchmark: not run yet", "statusInfo:")
 benchmarkResult's setHidden:true
 set prefillResult to my addItem(mainMenu, "Prefill: unavailable", "statusInfo:")
 set ttftResult to my addItem(mainMenu, "Time to first token: unavailable", "statusInfo:")
 my hideBenchmarkResults()
 set benchmarkPath to ((current application's NSHomeDirectory()) as text) & "/Library/Logs/TensorFoldBar-benchmark.txt"
 mainMenu's addItem:(current application's NSMenuItem's separatorItem())
 my addItem(mainMenu, "Copy API URL", "copyURL:")
 my addItem(mainMenu, "Show log…", "showLog:")
 set updateItem to my addItem(mainMenu, "Update TensorFold to latest…", "updateEngine:")
 mainMenu's addItem:(current application's NSMenuItem's separatorItem())
 my addItem(mainMenu, "Quit AI Toolbar", "quitApp:")
 statusItem's setMenu:mainMenu
 set pollTimer to current application's NSTimer's scheduledTimerWithTimeInterval:3 target:me selector:"refresh:" userInfo:(missing value) repeats:true
 my adoptRunningDownload()
 my refresh:(missing value)
 if adoptedPattern is "" then my startServer:(missing value)
end run

on shellOutput(command)
 try
  set shellTask to current application's NSTask's new()
  set pipeOut to current application's NSPipe's pipe()
  shellTask's setLaunchPath:"/bin/sh"
  shellTask's setArguments:{"-c", command}
  shellTask's setStandardOutput:pipeOut
  shellTask's |launch|()
  set outputData to (pipeOut's fileHandleForReading())'s readDataToEndOfFile()
  shellTask's waitUntilExit()
  return ((current application's NSString's alloc())'s initWithData:outputData encoding:(current application's NSUTF8StringEncoding)) as text
 on error
  return ""
 end try
end shellOutput

-- A download left running by an earlier copy of this app keeps going; watch it instead of starting a second one.
on adoptRunningDownload()
 if (not useOMLX) and my isLocalQwen4() then return
 -- The bracket keeps each pattern from matching the shell that runs pgrep.
 set ownPattern to "[d]ownload.sh " & modelID
 set enginePattern to "[t]ensorfold-native pull " & modelID
 if (my shellOutput("/usr/bin/pgrep -f " & quoted form of ownPattern)) is not "" then
  set adoptedPattern to ownPattern
  set adoptedIsEngine to false
 else if (my shellOutput("/usr/bin/pgrep -f " & quoted form of enginePattern)) is not "" then
  set adoptedPattern to enginePattern
  set adoptedIsEngine to true
 end if
 if adoptedPattern is not "" then set phase to "Downloading model"
end adoptRunningDownload

-- "42% (60.1 of 143.4 GiB)" for the download in progress, or "" before the first reading.
on downloadProgress()
 if adoptedIsEngine then
  -- TensorFold's own pull prints "<got> of <needed this run> GiB" lines to the log.
  return my shellOutput("/usr/bin/tail -c 4096 " & quoted form of logPath & " | /usr/bin/tr '\\r' '\\n' | /usr/bin/grep -o '[0-9.]* of [0-9.]* GiB' | /usr/bin/tail -1 | /usr/bin/awk '$3 > 0 { printf \"%d%% (%s of %s GiB)\", $1 * 100 / $3, $1, $3 }'")
 end if
 return my shellOutput("/usr/bin/awk '$2 > 0 { printf \"%d%% (%.1f of %.1f GiB)\", $1 * 100 / $2, $1 / 1073741824, $2 / 1073741824 }' " & quoted form of progressPath & " 2>/dev/null")
end downloadProgress

-- The repository with its pinned revision, if it has one.
on pinnedTarget()
 set revision to item modelIndex of modelRevisions
 if revision is "" then return modelID
 return modelID & "@" & revision
end pinnedTarget

on isLocalQwen4()
 return modelID is "dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp"
end isLocalQwen4

on qwen4Root()
 return ((current application's NSHomeDirectory()) as text) & "/.local/share/tensorfold-qwen4/"
end qwen4Root

on isInkling()
 return modelID is "thinkingmachines/Inkling-2-Mini"
end isInkling

-- What `serve` runs with: the model under its own id, with `local-model` as an alias. Inkling
-- reads images and always reasons, so it gets --vision and not --no-thinking.
on serveArguments()
 set args to {"serve", modelID, "--name", item modelIndex of servedNames, "--alias", "local-model", "--host", "127.0.0.1", "--port", "8080", "--context", contextTokens as text, "--parallel", "8", "--no-update-check"}
 if my isLocalQwen4() then
  set item 2 of args to (my qwen4Root()) & item modelIndex of servedNames
  set end of args to "--backend"
  set end of args to "mlx"
 end if
 if my isInkling() then
  set end of args to "--vision"
 else
  set end of args to "--no-thinking"
 end if
 return args
end serveArguments

on launchDownload()
 set pullTarget to my pinnedTarget()
 set resourceDir to ((current application's NSBundle's mainBundle())'s resourcePath()) as text
 (current application's NSFileManager's defaultManager())'s removeItemAtPath:progressPath |error|:(missing value)
 set worker to current application's NSTask's new()
 worker's setLaunchPath:"/bin/bash"
 worker's setArguments:{resourceDir & "/download.sh", pullTarget, progressPath}
 worker's setStandardOutput:logHandle
 worker's setStandardError:logHandle
 worker's |launch|()
end launchDownload

on addItem(theMenu, theTitle, theAction)
 set menuEntry to (current application's NSMenuItem's alloc())'s initWithTitle:theTitle action:theAction keyEquivalent:""
 if theAction is not "" then menuEntry's setTarget:me
 theMenu's addItem:menuEntry
 return menuEntry
end addItem

on updatedRuntimePath()
 return ((current application's NSHomeDirectory()) as text) & "/Library/Application Support/TensorFold Bar/runtime"
end updatedRuntimePath

on binaryPath()
 if my isLocalQwen4() then return (my qwen4Root()) & "venv/bin/tensorfold"
 if my isInkling() then return ((current application's NSHomeDirectory()) as text) & inklingRuntime
 set fileManager to current application's NSFileManager's defaultManager()
 set runtimePath to my updatedRuntimePath()
 set updatedBinary to runtimePath & "/bin/tensorfold-native"
 if (fileManager's isExecutableFileAtPath:updatedBinary) as boolean then return updatedBinary
 set previousBinary to runtimePath & ".previous/bin/tensorfold-native"
 if (fileManager's isExecutableFileAtPath:previousBinary) as boolean then return previousBinary
 return (((current application's NSBundle's mainBundle())'s resourcePath()) as text) & "/runtime/bin/tensorfold-native"
end binaryPath

on launchWorker(args)
 set worker to (current application's NSTask's alloc())'s init()
 worker's setLaunchPath:(my binaryPath())
 worker's setArguments:args
 worker's setStandardOutput:logHandle
 worker's setStandardError:logHandle
 worker's |launch|()
end launchWorker

on startServer:sender
 if worker is not missing value or adoptedPattern is not "" then return
 if (not useOMLX) and my isInkling() and not ((current application's NSFileManager's defaultManager())'s isExecutableFileAtPath:(my binaryPath())) as boolean then
  set phase to "Stopped"
  my showMessage("Inkling 2 Mini needs its own TensorFold build", "TensorFold's release cannot load Inkling yet. Build pull request #4337 merged with #4124 in ~/GitHub/TensorFold-inkling with Zig 0.17.0 (zig build native -Dcpu=apple_m1 -Doptimize=ReleaseFast), then start again.")
  my refresh:(missing value)
  return
 end if
 try
  set localDir to ((current application's NSHomeDirectory()) as text) & "/.omlx/models/" & (lastPathComponent() of (current application's NSString's stringWithString:modelID) as text)
  set hasLocalOMLX to ((current application's NSFileManager's defaultManager())'s fileExistsAtPath:(localDir & "/config.json")) as boolean
  if (useOMLX and hasLocalOMLX) or ((not useOMLX) and my isLocalQwen4()) then
   my startSelectedEngine()
  else
   set phase to "Downloading model"
   my launchDownload()
  end if
 on error err
  set worker to missing value
  set phase to "Could not start — see log"
  set alertBox to current application's NSAlert's new()
  alertBox's setMessageText:"AI Toolbar could not start"
  alertBox's setInformativeText:err
  alertBox's runModal()
 end try
 my refresh:(missing value)
end startServer:

on startSelectedEngine()
 if useOMLX then
  set resDir to ((current application's NSBundle's mainBundle())'s resourcePath()) as text
  set worker to current application's NSTask's new()
  worker's setLaunchPath:"/bin/bash"
  worker's setArguments:{resDir & "/serve-omlx.sh", my pinnedTarget(), contextTokens as text}
  worker's setStandardOutput:logHandle
  worker's setStandardError:logHandle
  worker's |launch|()
 else
  my launchWorker(my serveArguments())
 end if
 set phase to "Running"
end startSelectedEngine

on engineName()
 if useOMLX then return "oMLX"
 return "TensorFold"
end engineName

on refreshEngineMenu()
 set engine to my engineName()
 startItem's setTitle:("Start " & engine)
 stopItem's setTitle:("Stop " & engine & " and release RAM")
 if paused then
  pauseItem's setTitle:("Resume " & engine)
 else
  pauseItem's setTitle:("Pause " & engine)
 end if
 omlxItem's setState:(useOMLX as integer)
 tensorFoldItem's setState:((not useOMLX) as integer)
 updateItem's setHidden:(useOMLX or my isLocalQwen4() or my isInkling())
end refreshEngineMenu

on selectEngine:sender
 if benchmarkTask is not missing value or adoptedPattern is not "" then return
 if worker is not missing value and phase is not "Running" then return
 set selectedOMLX to (sender's tag() as integer) is 1
 if selectedOMLX is useOMLX then return
 set useOMLX to selectedOMLX
 my refreshEngineMenu()
 my hideBenchmarkResults()
 set benchmarkButtonTitle to "Run benchmark"
 (current application's NSUserDefaults's standardUserDefaults())'s setBool:useOMLX forKey:"useOMLX"
 my syncHarness()
 if phase is "Running" then
  set restartPending to true
  my stopServer:(missing value)
 else
  my refresh:(missing value)
 end if
end selectEngine:

on togglePause:sender
 if worker is missing value then return
 if phase is not "Running" then return
 if paused then
  if (worker's resume()) as boolean then set paused to false
 else
  if (worker's suspend()) as boolean then set paused to true
 end if
 my refresh:(missing value)
end togglePause:

on stopServer:sender
 my cancelBenchmark()
 if adoptedPattern is not "" then
  if adoptedIsEngine then
   set alertBox to current application's NSAlert's new()
   alertBox's setMessageText:"Stop TensorFold's download?"
   alertBox's setInformativeText:"This download was started by an older TensorFold Bar through TensorFold itself, which keeps only finished files when it stops. Files still in progress would start over. Downloads this version starts resume where they stopped."
   alertBox's addButtonWithTitle:"Keep downloading"
   alertBox's addButtonWithTitle:"Stop anyway"
   if (alertBox's runModal()) as integer is not 1001 then return
  end if
  my shellOutput("/usr/bin/pkill -TERM -f " & quoted form of adoptedPattern)
  set adoptedPattern to ""
  set adoptedIsEngine to false
  set phase to "Stopped"
  my refresh:(missing value)
  return
 end if
 if worker is not missing value then
  if paused then worker's resume()
  if (worker's isRunning()) as boolean then
   worker's terminate()
   set paused to false
   set phase to "Stopping"
   my refresh:(missing value)
   return
  end if
 end if
 set worker to missing value
 set paused to false
 set phase to "Stopped"
 my refresh:(missing value)
end stopServer:

on refresh:sender
 my refreshEngineMenu()
 if benchmarkTask is not missing value then
  if not ((benchmarkTask's isRunning()) as boolean) then
   if ((benchmarkTask's terminationStatus()) as integer) is 0 then
    set resultText to current application's NSString's stringWithContentsOfFile:benchmarkPath encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)
    if resultText is not missing value then
     set resultRows to resultText's componentsSeparatedByString:(current application's NSString's stringWithString:(character id 10))
     if (resultRows's |count|()) as integer is not 3 then error "Incomplete benchmark results"
     set firstRow to (resultRows's objectAtIndex:0) as text
     if firstRow starts with "Benchmark:" and benchmarkLabel is not "" then set firstRow to "Benchmark (" & benchmarkLabel & "):" & (text 11 thru -1 of firstRow)
     benchmarkResult's setTitle:firstRow
     prefillResult's setTitle:(resultRows's objectAtIndex:1)
     ttftResult's setTitle:(resultRows's objectAtIndex:2)
     benchmarkResult's setHidden:false
     prefillResult's setHidden:false
     ttftResult's setHidden:false
     set benchmarkButtonTitle to "Run benchmark"
    else
     set benchmarkButtonTitle to "Benchmark failed — retry"
    end if
   else
    my hideBenchmarkResults()
    set benchmarkButtonTitle to "Benchmark failed — retry"
   end if
   set benchmarkTask to missing value
  end if
 end if
 if worker is not missing value then
  if not ((worker's isRunning()) as boolean) then
   set resultCode to (worker's terminationStatus()) as integer
   set worker to missing value
   if phase is "Downloading model" and resultCode is 0 then
    -- TensorFold confirms the files it finds cached before serving them.
    try
     if useOMLX then
      my startSelectedEngine()
     else
      my launchWorker({"pull", my pinnedTarget()})
      set phase to "Checking model"
     end if
    on error
     set worker to missing value
     set phase to "Check failed — see log"
    end try
   else if phase is "Downloading model" then
    set phase to "Download paused — Start resumes it"
   else if phase is "Checking model" and resultCode is 0 then
    try
     my startSelectedEngine()
    on error
     set worker to missing value
     set phase to "Start failed — see log"
    end try
   else if phase is "Updating" then
    if resultCode is 0 then
     set phase to "Updated — ready to start"
    else
     set phase to "Update failed — see log"
    end if
   else if phase is "Stopping" then
    set phase to "Stopped"
    if restartPending then
     set restartPending to false
     set worker to missing value
     my startServer:(missing value)
     return
    end if
   else
    set phase to "Exited (" & resultCode & ") — see log"
   end if
   set paused to false
  end if
 end if
 if adoptedPattern is not "" then
  if (my shellOutput("/usr/bin/pgrep -f " & quoted form of adoptedPattern)) is "" then
   -- The adopted download ended; Start downloads whatever it left missing (nothing, when it finished) and serves.
   set adoptedPattern to ""
   set adoptedIsEngine to false
   my startServer:(missing value)
   return
  end if
 end if
 set labelText to phase
 set progressText to ""
 if phase is "Downloading model" then
  set progressText to my downloadProgress()
  if progressText is not "" then set labelText to "Downloading model " & progressText
 end if
 if paused then set labelText to "Paused"
 set ramText to my availableRAM()
 -- The menu bar shows only what needs attention: a pause mark or the download percentage.
 set marker to ""
 if paused then set marker to " Ⅱ"
 if progressText is not "" then set marker to marker & " " & (word 1 of progressText) & "%"
 (statusItem's button())'s setTitle:("AI Toolbar" & marker & " · " & ramText & " GB available")
 set dotColor to current application's NSColor's secondaryLabelColor()
 if phase is "Running" then set dotColor to current application's NSColor's systemGreenColor()
 if paused then set dotColor to current application's NSColor's systemOrangeColor()
 if phase is "Updating" or phase is "Downloading model" or phase is "Checking model" then set dotColor to current application's NSColor's systemOrangeColor()
 set statusTitle to (current application's NSMutableAttributedString's alloc())'s initWithString:("● " & my engineName() & " — " & labelText & " · " & item modelIndex of modelNames)
 statusTitle's addAttribute:(current application's NSForegroundColorAttributeName) value:(current application's NSColor's labelColor()) range:{location:0, |length|:(statusTitle's |length|())}
 statusTitle's addAttribute:(current application's NSForegroundColorAttributeName) value:dotColor range:{location:0, |length|:1}
 statusLine's setAttributedTitle:statusTitle
 modelItem's setTitle:("Model: " & item modelIndex of modelNames)
 repeat with modelOption in modelOptions
  if (modelOption's tag() as integer) is modelIndex then
   modelOption's setState:1
  else
   modelOption's setState:0
  end if
 end repeat
 set canSelectEngine to (benchmarkTask is missing value and adoptedPattern is "" and (worker is missing value or phase is "Running"))
 omlxItem's setEnabled:canSelectEngine
 tensorFoldItem's setEnabled:canSelectEngine
 startItem's setEnabled:(worker is missing value and adoptedPattern is "")
 pauseItem's setEnabled:(phase is "Running")
 stopItem's setEnabled:(worker is not missing value or adoptedPattern is not "")
 updateItem's setEnabled:(worker is missing value and adoptedPattern is "")
 benchmarkItem's setEnabled:(phase is "Running" and not paused and benchmarkTask is missing value)
 contextItem's setTitle:("Context: " & my contextLabel(contextTokens))
 repeat with optionItem in contextOptions
  optionItem's setHidden:((optionItem's tag() as integer) > (item modelIndex of modelMaxContext))
  if (optionItem's tag() as integer) is contextTokens then
   optionItem's setState:1
  else
   optionItem's setState:0
  end if
 end repeat
 set effectiveLimit to my effectiveOutputLimit()
 outputItem's setTitle:("Harness reply limit: " & effectiveLimit & " tokens")
 repeat with optionItem in outputOptions
  set candidate to optionItem's tag() as integer
  optionItem's setHidden:(candidate ≥ contextTokens)
  optionItem's setState:((candidate is effectiveLimit) as integer)
 end repeat
 tokenSizeItem's setTitle:("Benchmark output tokens: " & benchmarkTokens)
 tokenSizeItem's setEnabled:(benchmarkTask is missing value)
 repeat with optionItem in tokenSizeOptions
  if (optionItem's tag() as integer) is benchmarkTokens then
   optionItem's setState:1
  else
   optionItem's setState:0
  end if
  optionItem's setEnabled:(benchmarkTask is missing value)
 end repeat
 if benchmarkTask is not missing value then
  benchmarkItem's setTitle:"Benchmark running…"
 else
  benchmarkItem's setTitle:benchmarkButtonTitle
 end if
 if benchmarkTask is not missing value then pauseItem's setEnabled:false
end refresh:

on statusInfo:sender
 -- Informational row stays enabled so macOS does not dim its status color.
end statusInfo:

on selectModel:sender
 if worker is not missing value or adoptedPattern is not "" or benchmarkTask is not missing value then
  my showMessage("Stop the server before changing models", "Stop the current server, then select the model you want to use.")
  return
 end if
 set selectedIndex to sender's tag() as integer
 if selectedIndex < 1 or selectedIndex > (count of modelRepos) then return
 set modelIndex to selectedIndex
 set modelID to item modelIndex of modelRepos
 my fitContextToModel()
 my syncHarness()
 (current application's NSUserDefaults's standardUserDefaults())'s setObject:modelID forKey:"selectedModelRepo"
 my hideBenchmarkResults()
 set benchmarkButtonTitle to "Run benchmark"
 set phase to "Stopped"
 my refresh:(missing value)
end selectModel:

on showMessage(theTitle, theMessage)
 set alertBox to current application's NSAlert's new()
 alertBox's setMessageText:theTitle
 alertBox's setInformativeText:theMessage
 alertBox's runModal()
end showMessage

on runBenchmark:sender
 if phase is not "Running" or paused or benchmarkTask is not missing value then return
 my hideBenchmarkResults()
 set benchmarkButtonTitle to "Run benchmark"
 set resourceDir to ((current application's NSBundle's mainBundle())'s resourcePath()) as text
 try
  set benchmarkLabel to my engineName() & ", " & (item modelIndex of modelNames) & ", " & my contextLabel(contextTokens)
  set benchmarkTask to current application's NSTask's new()
  benchmarkTask's setLaunchPath:"/usr/bin/ruby"
  benchmarkTask's setArguments:{resourceDir & "/benchmark.rb", benchmarkPath, benchmarkTokens as text}
  benchmarkTask's setStandardOutput:logHandle
  benchmarkTask's setStandardError:logHandle
  benchmarkTask's |launch|()
 on error
  set benchmarkTask to missing value
  set benchmarkButtonTitle to "Benchmark failed — retry"
 end try
 my refresh:(missing value)
end runBenchmark:

on cancelBenchmark()
 if benchmarkTask is not missing value then
  if (benchmarkTask's isRunning()) as boolean then benchmarkTask's terminate()
  set benchmarkTask to missing value
  my hideBenchmarkResults()
  set benchmarkButtonTitle to "Run benchmark"
 end if
end cancelBenchmark

on hideBenchmarkResults()
 benchmarkResult's setHidden:true
 if prefillResult is not missing value then prefillResult's setHidden:true
 if ttftResult is not missing value then ttftResult's setHidden:true
end hideBenchmarkResults

-- "64K" for 65536, "1M" for 1048576.
on contextLabel(tokens)
 if tokens ≥ 1048576 then return ((tokens div 1048576) as text) & "M"
 return ((tokens div 1024) as text) & "K"
end contextLabel

-- Lower the window to the largest choice the selected model declares when it asks for more.
on fitContextToModel()
 set limit to item modelIndex of modelMaxContext
 if contextTokens ≤ limit then return
 repeat with choice in contextChoices
  if (choice as integer) ≤ limit then set contextTokens to choice as integer
 end repeat
 (current application's NSUserDefaults's standardUserDefaults())'s setInteger:contextTokens forKey:"contextTokens"
 my syncHarness()
end fitContextToModel

on setContextTokens:sender
 set chosen to sender's tag() as integer
 if chosen is contextTokens then return
 my hideBenchmarkResults()
 set benchmarkButtonTitle to "Run benchmark"
 set contextTokens to chosen
 (current application's NSUserDefaults's standardUserDefaults())'s setInteger:contextTokens forKey:"contextTokens"
 my syncHarness()
 -- A running server keeps the window it started with; restart it so the new one applies.
 if phase is "Running" then
  set restartPending to true
  my stopServer:(missing value)
 end if
 my refresh:(missing value)
end setContextTokens:

-- Point DeepSeek Harness at the served model: its desktop profile (the app) and its headless profile
-- (dsh run by other programs, such as Lucia Engine's AI Assistant) get the model's name, the served
-- window (so compaction plans fit) and whether it reads images (harness-sync.sh).
on effectiveOutputLimit()
 -- Reserve room for the prompt when a smaller context is selected.
 if outputLimit < contextTokens then return outputLimit
 return contextTokens div 2
end effectiveOutputLimit

on setOutputLimit:sender
 set outputLimit to sender's tag() as integer
 (current application's NSUserDefaults's standardUserDefaults())'s setInteger:outputLimit forKey:"harnessOutputLimit"
 my syncHarness()
 my refresh:(missing value)
end setOutputLimit:

on syncHarness()
 set syncScript to (((current application's NSBundle's mainBundle())'s resourcePath()) as text) & "/harness-sync.sh"
 set inputs to "text"
 if my isInkling() or (useOMLX and my isLocalQwen4()) then set inputs to "text,image"
 repeat with profileName in {"desktop", "headless"}
  set patchPath to ((current application's NSHomeDirectory()) as text) & "/.dsh/profiles/" & profileName & "/cordis.patch.yml"
  my shellOutput("/bin/bash " & quoted form of syncScript & " " & quoted form of patchPath & " " & quoted form of (item modelIndex of modelNames) & " " & contextTokens & " " & inputs & " " & my effectiveOutputLimit() & " >> " & quoted form of logPath & " 2>&1")
 end repeat
end syncHarness

on setBenchmarkTokens:sender
 if benchmarkTask is not missing value then return
 set benchmarkTokens to sender's tag() as integer
 (current application's NSUserDefaults's standardUserDefaults())'s setInteger:benchmarkTokens forKey:"benchmarkTokens"
 my hideBenchmarkResults()
 my refresh:(missing value)
end setBenchmarkTokens:

on availableRAM()
 try
  -- Free + inactive + speculative pages: reclaimable memory estimate.
  set memoryTask to current application's NSTask's new()
  set pipeOut to current application's NSPipe's pipe()
  memoryTask's setLaunchPath:"/bin/sh"
  memoryTask's setArguments:{"-c", "/usr/bin/vm_stat | /usr/bin/awk 'NR==1 { for(i=1;i<=NF;i++) if($i==\"of\") p=$(i+1) } /^Pages free:|^Pages inactive:|^Pages speculative:/ { gsub(/[^0-9]/,\"\",$NF); n+=$NF } END { printf \"%.1f\", n*p/1073741824 }'"}
  memoryTask's setStandardOutput:pipeOut
  memoryTask's |launch|()
  set outputData to (pipeOut's fileHandleForReading())'s readDataToEndOfFile()
  return ((current application's NSString's alloc())'s initWithData:outputData encoding:(current application's NSUTF8StringEncoding)) as text
 on error
  return "?"
 end try
end availableRAM

on copyURL:sender
 set pb to current application's NSPasteboard's generalPasteboard()
 pb's clearContents()
 pb's setString:"http://127.0.0.1:8080/v1" forType:(current application's NSPasteboardTypeString)
end copyURL:

on showLog:sender
 (current application's NSWorkspace's sharedWorkspace())'s openFile:logPath
end showLog:

on updateEngine:sender
 if useOMLX or my isLocalQwen4() or my isInkling() then return
 if worker is not missing value then return
 set resourceDir to (current application's NSBundle's mainBundle()'s resourcePath()) as text
 set worker to current application's NSTask's new()
 worker's setLaunchPath:"/bin/bash"
 worker's setArguments:{resourceDir & "/update.sh", my updatedRuntimePath()}
 worker's setStandardOutput:logHandle
 worker's setStandardError:logHandle
 set phase to "Updating"
 try
  worker's |launch|()
 on error
  set worker to missing value
  set phase to "Update failed — see log"
 end try
 my refresh:(missing value)
end updateEngine:

on quitApp:sender
 my cancelBenchmark()
 if worker is not missing value then
  if paused then worker's resume()
  if (worker's isRunning()) as boolean then worker's terminate()
 end if
 continue quit
end quitApp:

on quit
 my cancelBenchmark()
 if worker is not missing value then
  if paused then worker's resume()
  if (worker's isRunning()) as boolean then worker's terminate()
 end if
 if pollTimer is not missing value then pollTimer's invalidate()
 continue quit
end quit
