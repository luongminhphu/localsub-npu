; NSIS hooks for the Tauri installer.
;
; The bundled worker (worker\localsub-worker.exe) can outlive the desktop app: Claude Desktop,
; Claude Code, VS Code or Perplexity start it as a stdio MCP server (`localsub-worker.exe mcp`)
; and keep it running. Its loaded DLLs (VCRUNTIME140.dll, python3*.dll, OpenVINO) are then locked
; and the installer fails with "Can't write ... VCRUNTIME140.dll". Stopping them once is not
; enough: an AI app restarts its MCP server on the next request and the desktop app may start a
; job, so after stopping, the installer checks that the worker is really free and asks the user
; to close those apps when it is not. Saved as UTF-8 with BOM for the Vietnamese message.

!include LogicLib.nsh

!define LOCALSUB_WORKER_EXE "$INSTDIR\worker\localsub-worker.exe"
!define LOCALSUB_STOP_TRIES 5

!macro LOCALSUB_STOP_WORKERS
  DetailPrint "Stopping LocalSub worker processes in $INSTDIR"
  ; Win32_Process (CIM) gives ExecutablePath even from this 32-bit installer, where Get-Process
  ; cannot read the path of a 64-bit process. A worker whose path cannot be read is stopped too:
  ; it may be one of ours, and it would keep the files locked.
  nsExec::ExecToLog `"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "$$dir = [IO.Path]::GetFullPath('$INSTDIR\worker\'); Get-CimInstance Win32_Process | Where-Object { $$_.Name -eq 'localsub-worker.exe' -and (-not $$_.ExecutablePath -or $$_.ExecutablePath.StartsWith($$dir, [StringComparison]::OrdinalIgnoreCase)) } | ForEach-Object { Stop-Process -Id $$_.ProcessId -Force -ErrorAction SilentlyContinue }"`
  Pop $0
  ; Give Windows a moment to release the file handles.
  Sleep 1000
!macroend

; Stop the workers until the worker executable can be opened for writing (a running image
; cannot), retrying a few times; then ask the user, or abort a silent install.
!macro LOCALSUB_FREE_WORKER
  Push $R8
  Push $R9
  StrCpy $R9 0
  ${Do}
    !insertmacro LOCALSUB_STOP_WORKERS
    ${IfNot} ${FileExists} "${LOCALSUB_WORKER_EXE}"
      ${Break} ; first install: nothing to free
    ${EndIf}
    ClearErrors
    FileOpen $R8 "${LOCALSUB_WORKER_EXE}" a ; opens without changing the file
    ${IfNot} ${Errors}
      FileClose $R8
      ${Break}
    ${EndIf}
    IntOp $R9 $R9 + 1
    ${If} $R9 >= ${LOCALSUB_STOP_TRIES}
      MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "LocalSub worker vẫn đang chạy nên chưa cập nhật được.$\r$\nĐóng app LocalSub NPU (hoặc chờ job xong) và các app dùng MCP localsub-npu (Claude Desktop, Claude Code, VS Code, Perplexity), rồi bấm Retry.$\r$\n$\r$\nLocalSub worker is still running. Close LocalSub NPU (or wait for its job) and any app using the localsub-npu MCP server (Claude Desktop, Claude Code, VS Code, Perplexity), then press Retry." /SD IDCANCEL IDRETRY +2
      Abort
      StrCpy $R9 0
    ${EndIf}
  ${Loop}
  Pop $R9
  Pop $R8
!macroend

!macro NSIS_HOOK_PREINSTALL
  !insertmacro LOCALSUB_FREE_WORKER
!macroend

!macro NSIS_HOOK_PREUNINSTALL
  !insertmacro LOCALSUB_FREE_WORKER
!macroend
