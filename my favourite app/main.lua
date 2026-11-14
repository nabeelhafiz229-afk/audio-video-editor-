require "import"
import "android.widget.*"
import "android.view.*"
import "android.app.*"
import "android.content.*"
import "android.text.*"
import "android.view.Gravity"
import "android.media.MediaPlayer"
import "android.media.MediaExtractor"
import "android.media.MediaMuxer"
import "android.media.MediaFormat"
import "android.media.MediaCodec"
import "java.nio.ByteBuffer"
import "java.io.File"
import "java.text.SimpleDateFormat"
import "java.util.Date"
import "android.os.Handler"
import "android.os.Looper"
import "java.lang.Thread"
import "java.lang.Runnable"
import "java.util.ArrayList"
import "android.media.MediaMetadataRetriever"
import "android.media.MediaScannerConnection"
import "android.media.AudioRecord"
import "java.io.FileOutputStream"
import "java.io.FileInputStream"
import "java.nio.ByteOrder"
import "android.media.MediaRecorder"
import "android.os.StrictMode"
import "android.os.Environment"
import "android.speech.tts.TextToSpeech"
import "java.util.Locale"
import "android.os.Bundle"
import "android.net.Uri"
import "android.content.Intent"

-- ===================== Button icons (for sighted users) =====================
-- Every Button gets a small picture next to its text. The picture is only a drawing,
-- so the screen reader still reads just the button text, exactly as before.
do
local btnIconRules = {
  { "add pictures", "\u{1F5BC}\u{FE0F}" },
  { "clear pictures", "\u{2716}\u{FE0F}" },
  { "play / pause", "\u{23EF}\u{FE0F}" },
  { "start recording", "\u{1F399}\u{FE0F}" },
  { "stop recording", "\u{23F9}\u{FE0F}" },
  { "delete", "\u{1F5D1}\u{FE0F}" },
  { "select", "\u{1F4C2}" },
  { "record", "\u{1F399}\u{FE0F}" },
  { "stop", "\u{23F9}\u{FE0F}" },
  { "pause", "\u{23F8}\u{FE0F}" },
  { "resume", "\u{25B6}\u{FE0F}" },
  { "back 10", "\u{23EA}" },
  { "forward 10", "\u{23E9}" },
  { "play", "\u{25B6}\u{FE0F}" },
  { "set start", "\u{1F4CD}" },
  { "set end", "\u{1F4CD}" },
  { "set split", "\u{1F4CD}" },
  { "start time", "\u{23F1}\u{FE0F}" },
  { "end time", "\u{23F1}\u{FE0F}" },
  { "effect start", "\u{23F1}\u{FE0F}" },
  { "split time", "\u{2702}\u{FE0F}" },
  { "add file", "\u{2795}" },
  { "remove last", "\u{2796}" },
  { "clear list", "\u{2716}\u{FE0F}" },
  { "start process", "\u{1F680}" },
  { "how to use", "\u{2753}" },
  { "background", "\u{1F50B}" },
  { "support", "\u{1F4AC}" },
  { "exit", "\u{1F6AA}" },
  { "share", "\u{1F4E4}" },
  { "apply", "\u{2705}" },
  { "main screen", "\u{1F3E0}" },
  { "cancel", "\u{274C}" },
  { "save", "\u{1F4BE}" },
  { "open", "\u{1F4C2}" },
  { "copy", "\u{1F4CB}" },
  { "close", "\u{274C}" },
}

local function btnIconFor(text)
  local t = string.lower(tostring(text or ""))
  for _, r in ipairs(btnIconRules) do
    if string.find(t, r[1], 1, true) then return r[2] end
  end
  return nil
end

local btnIconCache = {}
local btnIconPx = nil

local function btnIconDrawable(emoji)
  local d = btnIconCache[emoji]
  if d ~= nil then return d end
  local ok, res = pcall(function()
    local res = activity.getResources()
    local density = res.getDisplayMetrics().density
    local size = math.floor(26 * density + 0.5)
    btnIconPx = size
    local Bitmap = luajava.bindClass("android.graphics.Bitmap")
    local Config = luajava.bindClass("android.graphics.Bitmap$Config")
    local bmp = Bitmap.createBitmap(size, size, Config.ARGB_8888)
    local cv = luajava.new(luajava.bindClass("android.graphics.Canvas"), bmp)
    local p = luajava.new(luajava.bindClass("android.graphics.Paint"), 1)
    p.setTextSize(size * 0.78)
    p.setTextAlign(luajava.bindClass("android.graphics.Paint$Align").CENTER)
    local fm = p.getFontMetrics()
    cv.drawText(emoji, size / 2, size / 2 - (fm.ascent + fm.descent) / 2, p)
    local dr = luajava.new(luajava.bindClass("android.graphics.drawable.BitmapDrawable"), res, bmp)
    dr.setBounds(0, 0, size, size)
    return dr
  end)
  if ok then
    btnIconCache[emoji] = res
    return res
  end
  return nil
end

local function applyBtnIcon(b, text)
  local emoji = btnIconFor(text)
  local d = nil
  if emoji ~= nil then d = btnIconDrawable(emoji) end
  if d ~= nil then
    b.setCompoundDrawables(d, nil, nil, nil)
    b.setCompoundDrawablePadding(math.floor(10 * activity.getResources().getDisplayMetrics().density))
  else
    b.setCompoundDrawables(nil, nil, nil, nil)
  end
end

local function attachBtnIcon(b)
  pcall(function()
    local w = luajava.createProxy("android.text.TextWatcher", {
      beforeTextChanged = function(s, a, c, d) end,
      onTextChanged = function(s, a, c, d) end,
      afterTextChanged = function(e)
        pcall(applyBtnIcon, b, tostring(e))
      end,
    })
    b.addTextChangedListener(w)
  end)
end

local RealButton = Button
Button = function(c)
  local b = RealButton(c)
  attachBtnIcon(b)
  return b
end
end
-- ===========================================================================

local ctx = activity
local primary_file_uri = nil
local primary_file_name = nil
local primary_file_duration = 0
local secondary_file_uri = nil
local secondary_file_name = nil

local videoPreviewPlayer = MediaPlayer()
local secondaryPreviewPlayer = MediaPlayer()
local uiHandler = Handler(Looper.getMainLooper())
local is_video_previewing = false
local is_playing = false
local active_preview_mode = 0

local primaryFileTV = nil
local secondaryFileTV = nil
local dynamicLayout = nil
local previewContainer = nil
local previewBtn = nil
local playStartBtn = nil
local playEndBtn = nil
local current_operation = 16
local mainScrollView, voOnResult = nil, false
local voPendingUri, voPendingName, voRoot = nil, nil, nil
local voResultUri, voResultPublic = nil, nil
local voRecExports = {}
local trim_mode = "keep"
local compress_cancel = false
local startPrefix = "Start Time: "
local optSpinner, splitModeSpinner, splitPartsET = nil, nil, nil
local optSpinner2, speedET, joinCB = nil, nil, nil
local volModeSp, volAmtSp, fadeInSp, fadeOutSp = nil, nil, nil, nil
local scaleET = nil
local picture_list, picTV = {}, nil
local a2vTransSp, a2vMotionSp, a2vTimeSp, a2vShapeSp, a2vFitSp, v2aFmtSp, a2vQualitySp = nil, nil, nil, nil, nil, nil, nil
local uiSelBtn, uiExecBtn = nil, nil
local merge_list, merge_pick, mergeTV = {}, false, nil
local compressSpinner = nil
local primary_file_size = 0

local startTimeBtn = nil
local endTimeBtn = nil
local secondaryFileBtn = nil
local posRunnable = nil
local playFullBtn = nil
local posTV = nil

local prefs = ctx.getSharedPreferences("AudioVideoEditorPrefs", Context.MODE_PRIVATE)

local act = ctx
local SDK = 21
pcall(function() SDK = tonumber(luajava.bindClass("android.os.Build$VERSION").SDK_INT) or 21 end)
local mainPath, bgmPath = nil, nil
local running = false
local job = nil
local lblStatus, spVol, spMain, spPrevLen, spPrevStart, cbDuck, spDuck, cbLoop, resultBox
local resultPath, resultIsVideo = nil, false
local resultUri = nil
local R = {}
local recording = false
local BG = {}
BG.duckNames = { "Light", "Medium", "Strong" }
BG.duckGain = { 0.4, 0.2, 0.08 }
BG.mixDepth = { 0.75, 0.4, 0.1 }
BG.mixLift = { 1.5, 1.8, 2.4 }
BG.mixDuckNames = {
  "Light - music stays clearly audible",
  "Medium - balanced",
  "Strong - music very low while you speak"
}
BG.mainGains = { 0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 2.5, 3 }
BG.sensVals = { 1.6, 1.0, 0.6 }
BG.sensNames = { "Low (ignores more noise)", "Medium", "High (catches soft voice)" }
BG.previewLens = { 30, 45, 60, 90 }
BG.previewStarts = { 0, 30, 60, 120, 300 }
BG.previewStartNames = { "From start", "From 30 seconds", "From 1 minute", "From 2 minutes", "From 5 minutes" }
local playFile
local handler = uiHandler

local function setT(view, text)
    if not view then return end
    view.setText(tostring(text))
end

local function showError(a, b)
    local title, msg = "Error", a
    if b ~= nil then title, msg = a, b end
    msg = tostring(msg)
    local ok = pcall(function()
        local sv = ScrollView(ctx)
        local tv = TextView(ctx)
        tv.setText(msg)
        tv.setTextIsSelectable(true)
        tv.setTextSize(15)
        tv.setPadding(40, 30, 40, 30)
        sv.addView(tv)
        local dlg = AlertDialog.Builder(ctx)
        dlg.setTitle(tostring(title))
        dlg.setView(sv)
        dlg.setPositiveButton("OK", nil)
        dlg.setNegativeButton("Copy Error", DialogInterface.OnClickListener({
            onClick = function()
                local cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
                cm.setPrimaryClip(ClipData.newPlainText("error", msg))
                Toast.makeText(ctx, "Copied", Toast.LENGTH_SHORT).show()
            end
        }))
        dlg.show()
    end)
    if not ok then Toast.makeText(ctx, msg, Toast.LENGTH_LONG).show() end
end

local function sanitizeName(name)
    if not name then return "" end
    local n = tostring(name):gsub('[\\/:*?"<>|]', "_")
    return n ~= "" and n or "media_file"
end

local function parseTimeMs(str)
    if not str or str == "" then return 0 end
    local h, m, sec, ms = tostring(str):match("(%d+):(%d+):(%d+)%.(%d+)")
    if h and m and sec and ms then
        return ((tonumber(h) * 60 + tonumber(m)) * 60 + tonumber(sec)) * 1000 + tonumber(ms)
    end
    m, sec, ms = tostring(str):match("(%d+):(%d+)%.(%d+)")
    if m and sec and ms then
        return (tonumber(m) * 60 + tonumber(sec)) * 1000 + tonumber(ms)
    end
    return 0
end

local function formatTimeMs(ms)
    ms = math.floor(tonumber(ms) or 0)
    if ms < 0 then ms = 0 end
    local totalSec = math.floor(ms / 1000)
    local h = math.floor(totalSec / 3600)
    local m = math.floor((totalSec % 3600) / 60)
    local sec = totalSec % 60
    local msec = ms % 1000
    return string.format("%02d:%02d:%02d.%03d", h, m, sec, msec)
end

local formatDurationMs = formatTimeMs

local function getMediaDuration(uri)
    local dur = 0
    pcall(function()
        local mp = MediaPlayer()
        mp.setDataSource(ctx, uri)
        mp.prepare()
        dur = mp.getDuration()
        mp.release()
    end)
    return dur
end

local is_primary_picking = false

local function getDisplayName(uri)
    local result = nil
    pcall(function()
        if tostring(uri.getScheme()) == "content" then
            local cursor = ctx.getContentResolver().query(uri, nil, nil, nil, nil)
            if cursor and cursor.moveToFirst() then
                local index = cursor.getColumnIndex("_display_name")
                if index ~= -1 then
                    result = cursor.getString(index)
                end
                cursor.close()
            end
        end
    end)
    if not result then
        result = tostring(uri.getPath())
        local cut = result:match(".*/(.*)")
        if cut then result = cut end
    end
    return result or "Unknown Media"
end

local function refreshMergeText()
    if not mergeTV then return end
    local total = #merge_list + (primary_file_uri and 1 or 0)
    local t = "Files to merge (joined in this order):"
    if total == 0 then
        t = t .. "\nNo file added yet"
    else
        if primary_file_uri then t = t .. "\n1. " .. tostring(primary_file_name) end
        for i, it in ipairs(merge_list) do
            t = t .. "\n" .. (i + (primary_file_uri and 1 or 0)) .. ". " .. tostring(it.name)
        end
    end
    t = t .. "\nTotal files: " .. total
    setT(mergeTV, t)
end

local function refreshPictureText()
    if not picTV then return end
    local t = "Pictures (shown in this order):"
    if #picture_list == 0 then
        t = t .. "\nNo picture added yet"
    else
        for i, it in ipairs(picture_list) do
            t = t .. "\n" .. i .. ". " .. tostring(it.name)
        end
    end
    t = t .. "\nTotal pictures: " .. #picture_list
    setT(picTV, t)
end

function openPicturePicker()
    local intent = Intent(Intent.ACTION_GET_CONTENT)
    intent.setType("image/*")
    intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
    intent.addCategory(Intent.CATEGORY_OPENABLE)
    local success, err = pcall(function()
        activity.startActivityForResult(intent, 10102)
    end)
    if not success then
        showError("File Picker Error", tostring(err))
    end
end

function openSystemFilePicker(isSecondary, mergeAdd)
    is_primary_picking = not isSecondary
    merge_pick = mergeAdd and true or false
    local intent = Intent(Intent.ACTION_GET_CONTENT)
    intent.setType("*/*")
    pcall(function()
        local S = luajava.bindClass("java.lang.String")
        intent.putExtra(Intent.EXTRA_MIME_TYPES, S{"audio/*", "video/*"})
    end)
    intent.addCategory(Intent.CATEGORY_OPENABLE)
    local success, err = pcall(function()
        activity.startActivityForResult(intent, 10101)
    end)
    if not success then
        showError("File Picker Error", tostring(err))
    end
end

function onActivityResult(requestCode, resultCode, data)
    local ok, err = pcall(function()
        if requestCode == 10102 and resultCode == Activity.RESULT_OK and data then
            local clip = data.getClipData()
            if clip ~= nil then
                for i = 0, clip.getItemCount() - 1 do
                    local u = clip.getItemAt(i).getUri()
                    table.insert(picture_list, { uri = u, name = getDisplayName(u) })
                end
            else
                local u = data.getData()
                if u then table.insert(picture_list, { uri = u, name = getDisplayName(u) }) end
            end
            pcall(refreshPictureText)
        end
        if requestCode == 10101 and resultCode == Activity.RESULT_OK and data then
            local uri = data.getData()
            if uri then
                local name = getDisplayName(uri)
                if is_primary_picking then
                    primary_file_uri = uri
                    primary_file_name = name
                    primary_file_duration = getMediaDuration(uri)
                    primary_file_size = 0
                    pcall(function()
                        local sp = ctx.getContentResolver().openFileDescriptor(uri, "r")
                        primary_file_size = sp.getStatSize()
                        sp.close()
                    end)
                    if primaryFileTV then setT(primaryFileTV, "Primary: " .. name) end
                    pcall(refreshMergeText)
                    if voOnFilePicked then pcall(voOnFilePicked, uri, name) end
                elseif merge_pick then
                    merge_pick = false
                    table.insert(merge_list, { uri = uri, name = name })
                    pcall(refreshMergeText)
                else
                    secondary_file_uri = uri
                    secondary_file_name = name
                    if secondaryFileTV then setT(secondaryFileTV, "Secondary: " .. name) end
                end
            end
        end
    end)
    if not ok then showError("Error", tostring(err)) end
end

local function showTimePickerDialog(isStart)
    local title = isStart and "Set Start Time" or "Set End Time"
    local layout = LinearLayout(ctx)
    layout.setOrientation(1)
    layout.setPadding(50, 40, 50, 40)

    local function addField(label)
        local tv = TextView(ctx)
        tv.setText(label)
        tv.setTextColor(0xFF000000)
        layout.addView(tv)
        local et = EditText(ctx)
        et.setInputType(InputType.TYPE_CLASS_NUMBER)
        et.setHint("0")
        layout.addView(et)
        return et
    end

    local hourET = addField("Hours:")
    local minET = addField("Minutes:")
    local secET = addField("Seconds:")
    local msET = addField("Milliseconds:")

    pcall(function()
        local btn = isStart and startTimeBtn or endTimeBtn
        local cur = btn and tostring(btn.getText()) or ""
        if not cur:find("Not Set") then
            local total = parseTimeMs(cur)
            if total > 0 then
                local t = math.floor(total / 1000)
                hourET.setText(tostring(math.floor(t / 3600)))
                minET.setText(tostring(math.floor((t % 3600) / 60)))
                secET.setText(tostring(t % 60))
                msET.setText(tostring(total % 1000))
            end
        end
    end)

    local builder = AlertDialog.Builder(ctx)
    builder.setTitle(title)
    builder.setView(layout)
    builder.setPositiveButton("OK", function()
        local h = tonumber(tostring(hourET.getText())) or 0
        local m = tonumber(tostring(minET.getText())) or 0
        local sec = tonumber(tostring(secET.getText())) or 0
        local ms = tonumber(tostring(msET.getText())) or 0
        local total = ((h * 60 + m) * 60 + sec) * 1000 + ms
        if primary_file_duration and primary_file_duration > 0 and total > primary_file_duration then
            total = primary_file_duration
            Toast.makeText(ctx, "Time was more than the media length, so it was set to the end", Toast.LENGTH_SHORT).show()
        end
        local formattedTime = formatTimeMs(total)
        if isStart and startTimeBtn then
            startTimeBtn.setText(startPrefix .. formattedTime)
        elseif not isStart and endTimeBtn then
            endTimeBtn.setText("End Time: " .. formattedTime)
        end
    end)
    builder.setNegativeButton("CANCEL", nil)
    builder.show()
end

local checkTimeRunnable = nil
local limitCheckRunnable = nil

local function stopVideoPreview()
    is_video_previewing = false
    is_playing = false
    active_preview_mode = 0
    if checkTimeRunnable then uiHandler.removeCallbacks(checkTimeRunnable) end
    if limitCheckRunnable then uiHandler.removeCallbacks(limitCheckRunnable) end
    if posRunnable then uiHandler.removeCallbacks(posRunnable) end
    if videoPreviewPlayer then
        pcall(function()
            if videoPreviewPlayer.isPlaying() then videoPreviewPlayer.stop() end
            videoPreviewPlayer.reset()
        end)
    end
    if secondaryPreviewPlayer then
        pcall(function()
            if secondaryPreviewPlayer.isPlaying() then secondaryPreviewPlayer.stop() end
            secondaryPreviewPlayer.reset()
        end)
    end
    if previewBtn then setT(previewBtn, "PLAY PREVIEW") end
    if playStartBtn then setT(playStartBtn, "PLAY FROM START") end
    if playEndBtn then setT(playEndBtn, "PLAY FROM END") end
    if playFullBtn then setT(playFullBtn, "PLAY / PAUSE (FULL MEDIA)") end
end

checkTimeRunnable = Runnable{
    run = function()
        if is_playing and videoPreviewPlayer and videoPreviewPlayer.isPlaying() then
            local eTime = 0
            if endTimeBtn then
                eTime = parseTimeMs(tostring(endTimeBtn.getText()))
            end
            if eTime > 0 and videoPreviewPlayer.getCurrentPosition() >= eTime then
                videoPreviewPlayer.pause()
                is_playing = false
                if previewBtn then setT(previewBtn, "PLAY PREVIEW") end
                return
            end
            uiHandler.postDelayed(checkTimeRunnable, 50)
        end
    end
}

local function playSegment(mode)
    if not primary_file_uri then return end
    local btn = (mode == 1) and playStartBtn or playEndBtn
    local idleText = (mode == 1) and "PLAY FROM START" or "PLAY FROM END"

    if active_preview_mode == mode then
        if is_playing and videoPreviewPlayer and videoPreviewPlayer.isPlaying() then
            videoPreviewPlayer.pause()
            is_playing = false
            if limitCheckRunnable then uiHandler.removeCallbacks(limitCheckRunnable) end
            if btn then setT(btn, "RESUME") end
            return
        elseif not is_playing and videoPreviewPlayer then
            videoPreviewPlayer.start()
            is_playing = true
            if limitCheckRunnable then uiHandler.postDelayed(limitCheckRunnable, 50) end
            if btn then setT(btn, "PAUSE") end
            return
        end
    end

    stopVideoPreview()
    active_preview_mode = mode
    is_video_previewing = true
    videoPreviewPlayer = MediaPlayer()

    local success, err = pcall(function()
        local pfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
        videoPreviewPlayer.setDataSource(pfd.getFileDescriptor())
        pfd.close()

        videoPreviewPlayer.setOnPreparedListener(MediaPlayer.OnPreparedListener{
            onPrepared = function(mp)
                local duration = mp.getDuration()
                local startPos = 0
                local stopTarget = duration

                if mode == 1 then
                    if startTimeBtn then
                        local sText = tostring(startTimeBtn.getText())
                        if not sText:find("Not Set") then
                            startPos = parseTimeMs(sText)
                        end
                    end
                    if startPos >= duration then startPos = 0 end
                    stopTarget = startPos + 10000
                    if stopTarget > duration then stopTarget = duration end
                else
                    local eTime = duration
                    if endTimeBtn then
                        local eText = tostring(endTimeBtn.getText())
                        if not eText:find("Not Set") then
                            local parsed = parseTimeMs(eText)
                            if parsed > 0 then
                                eTime = (parsed > duration) and duration or parsed
                            end
                        end
                    end
                    startPos = math.floor(eTime - 10000)
                    if startPos < 0 then startPos = 0 end
                    stopTarget = eTime
                end

                mp.seekTo(startPos)
                mp.start()
                is_playing = true
                if btn then setT(btn, "PAUSE") end
                if mode == 1 then
                    if playEndBtn then setT(playEndBtn, "PLAY FROM END") end
                else
                    if playStartBtn then setT(playStartBtn, "PLAY FROM START") end
                end

                limitCheckRunnable = Runnable{
                    run = function()
                        if active_preview_mode == mode and is_playing and videoPreviewPlayer and videoPreviewPlayer.isPlaying() then
                            local pos = videoPreviewPlayer.getCurrentPosition()
                            if pos >= stopTarget or pos >= duration then
                                videoPreviewPlayer.pause()
                                is_playing = false
                                active_preview_mode = 0
                                if btn then setT(btn, idleText) end
                                return
                            end
                            uiHandler.postDelayed(limitCheckRunnable, 50)
                        end
                    end
                }
                uiHandler.postDelayed(limitCheckRunnable, 50)
            end
        })

        videoPreviewPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{
            onCompletion = function(mp)
                stopVideoPreview()
            end
        })
        videoPreviewPlayer.prepareAsync()
    end)

    if not success then
        stopVideoPreview()
        showError("Preview Error", tostring(err))
    end
end

local function playVideoPreview()
    if not primary_file_uri then return end

    if is_video_previewing and ((videoPreviewPlayer and videoPreviewPlayer.isPlaying()) or (secondaryPreviewPlayer and secondaryPreviewPlayer.isPlaying())) then
        if videoPreviewPlayer.isPlaying() then videoPreviewPlayer.pause() end
        if secondaryPreviewPlayer.isPlaying() then secondaryPreviewPlayer.pause() end
        is_playing = false
        if checkTimeRunnable then uiHandler.removeCallbacks(checkTimeRunnable) end
        if previewBtn then setT(previewBtn, "PLAY PREVIEW") end
        return
    end

    if is_video_previewing and not is_playing then
        videoPreviewPlayer.start()
        is_playing = true
        uiHandler.postDelayed(checkTimeRunnable, 50)
        if previewBtn then setT(previewBtn, "PAUSE PREVIEW") end
        return
    end

    is_video_previewing = true
    videoPreviewPlayer = MediaPlayer()

    local success, err = pcall(function()
        local pfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
        videoPreviewPlayer.setDataSource(pfd.getFileDescriptor())
        pfd.close()

        videoPreviewPlayer.setOnPreparedListener(MediaPlayer.OnPreparedListener{
            onPrepared = function(mp)
                mp.start()
                is_playing = true
                if previewBtn then setT(previewBtn, "PAUSE PREVIEW") end
            end
        })

        videoPreviewPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{
            onCompletion = function(mp)
                if (current_operation == 4 or current_operation == 5) and secondary_file_uri then
                    secondaryPreviewPlayer = MediaPlayer()
                    local sPfd = ctx.getContentResolver().openFileDescriptor(secondary_file_uri, "r")
                    secondaryPreviewPlayer.setDataSource(sPfd.getFileDescriptor())
                    sPfd.close()
                    secondaryPreviewPlayer.setOnPreparedListener(MediaPlayer.OnPreparedListener{
                        onPrepared = function(sMp)
                            sMp.start()
                        end
                    })
                    secondaryPreviewPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{
                        onCompletion = function(sMp)
                            stopVideoPreview()
                        end
                    })
                    secondaryPreviewPlayer.prepareAsync()
                else
                    stopVideoPreview()
                end
            end
        })
        videoPreviewPlayer.prepareAsync()
    end)

    if not success then
        stopVideoPreview()
        showError("Preview Error", tostring(err))
    end
end

local function getDownloadPath(filename)
    local base = nil
    pcall(function() base = ctx.getExternalFilesDir(nil) end)
    if base == nil then base = ctx.getFilesDir() end
    local folder = File(tostring(base.getAbsolutePath()), "output")
    if not folder.exists() then folder.mkdirs() end
    return tostring(folder.getAbsolutePath()) .. "/" .. sanitizeName(filename)
end

local function checkPendingCompletionDialog()
    local details = prefs.getString("pending_completion_details", nil)
    if details then
        prefs.edit().remove("pending_completion_details").commit()
        local dlg = AlertDialog.Builder(ctx)
        dlg.setTitle("Process Completed")
        dlg.setMessage("Process has been successfully completed.\n\nDetails: " .. details)
        dlg.setPositiveButton("OK", nil)
        dlg.show()
    end
end




local function vis(box, v)
  if box then pcall(function() box.setVisibility(v) end) end
end

local function toast(msg)
  Toast.makeText(act, tostring(msg), Toast.LENGTH_LONG).show()
end

local function curLabel()
  if job and job.rec then return R.lblStatus end
  return lblStatus
end

local function status(t)
  curLabel().setText(tostring(t))
end

local function safe(fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then showError(err) end
  end
end

local FileUtils = nil
pcall(function() FileUtils = luajava.bindClass("android.os.FileUtils") end)

local function newArray(typeName, n)
  local Array = luajava.bindClass("java.lang.reflect.Array")
  local T = luajava.bindClass(typeName)
  return Array.newInstance(T.TYPE, n)
end

local function strArray(list)
  local Array = luajava.bindClass("java.lang.reflect.Array")
  local Class = luajava.bindClass("java.lang.Class")
  local arr = Array.newInstance(Class.forName("java.lang.String"), #list)
  for i, v in ipairs(list) do arr[i - 1] = v end
  return arr
end

local function copyStream(ins, outs)
  local buf = newArray("java.lang.Byte", 65536)
  while true do
    local n = ins.read(buf)
    if n < 0 then break end
    outs.write(buf, 0, n)
  end
end

local function cacheRoot()
  local d = nil
  pcall(function() d = act.getExternalCacheDir() end)
  if d == nil then pcall(function() d = act.getCacheDir() end) end
  if d == nil then error("Could not get a cache folder") end
  local f = File(tostring(d), "bgm")
  f.mkdirs()
  return f
end

local function copyToCache(uri, name)
  local dir = cacheRoot()
  local out = File(dir, name)
  local ins = act.getContentResolver().openInputStream(uri)
  local outs = FileOutputStream(out)
  local ok = pcall(function() FileUtils.copy(ins, outs) end)
  if not ok then
    ins.close()
    outs.close()
    ins = act.getContentResolver().openInputStream(uri)
    outs = FileOutputStream(out)
    copyStream(ins, outs)
  end
  ins.close()
  outs.close()
  return tostring(out.getAbsolutePath())
end


local function exportToDownloads(srcPath, displayName)
  local lower = tostring(displayName):lower()
  local mime = lower:match("%.mp4$") and "video/mp4" or (lower:match("%.wav$") and "audio/x-wav" or "audio/mp4")
  local result = {}
  local ok, err = pcall(function()
    if SDK >= 29 then
      local Dl = luajava.bindClass("android.provider.MediaStore$Downloads")
      local values = ContentValues()
      values.put("_display_name", tostring(displayName))
      values.put("mime_type", mime)
      values.put("relative_path", "Download/Audio Video Editor")
      local resolver = ctx.getContentResolver()
      local uri = resolver.insert(Dl.EXTERNAL_CONTENT_URI, values)
      if uri == nil then error("Could not create the file in Downloads") end
      local ins = FileInputStream(srcPath)
      local outs = resolver.openOutputStream(uri)
      copyStream(ins, outs)
      outs.close()
      ins.close()
      result.uri = uri
      result.where = "Downloads/Audio Video Editor/" .. tostring(displayName)
    else
      local dir = File(Environment.getExternalStoragePublicDirectory("Download"), "Audio Video Editor")
      if not dir.exists() then dir.mkdirs() end
      if not (dir.exists() and dir.canWrite()) then error("Downloads folder is not writable") end
      local dest = File(dir, tostring(displayName))
      if dest.exists() then
        dest = File(dir, os.time() .. "_" .. tostring(displayName))
      end
      local ins = FileInputStream(srcPath)
      local outs = FileOutputStream(dest)
      copyStream(ins, outs)
      outs.close()
      ins.close()
      result.path = tostring(dest.getAbsolutePath())
      result.where = result.path
      pcall(function()
        MediaScannerConnection.scanFile(ctx, strArray({ result.path }), strArray({ mime }), nil)
      end)
    end
  end)
  if not ok then return nil, tostring(err) end
  return result
end

local function videoInfo(path)
  local r = MediaMetadataRetriever()
  r.setDataSource(path)
  local hasVideo = tostring(r.extractMetadata(17)) == "yes"
  local rot = tonumber(tostring(r.extractMetadata(24))) or 0
  r.release()
  return hasVideo, rot
end

local function prepStage()
  return function()
    if not string.pack then
      error("This Lua version has no string.pack (Lua 5.3 is needed)")
    end
    local cache = cacheRoot()
    job.mainPcm = tostring(File(cache, "main.pcm").getAbsolutePath())
    job.bgmPcm = tostring(File(cache, "bgm.pcm").getAbsolutePath())
    job.mixPcm = tostring(File(cache, "mix.pcm").getAbsolutePath())
    return true
  end
end

local function decoderStage(srcKey, pcmKey, outKey, text)
  local s = {}
  return function()
    if not s.ex then
      status(text)
      local ex = MediaExtractor()
      ex.setDataSource(job[srcKey])
      local idx, fmt = -1, nil
      for i = 0, ex.getTrackCount() - 1 do
        local f = ex.getTrackFormat(i)
        local mime = tostring(f.getString("mime"))
        if mime:sub(1, 6) == "audio/" then
          idx = i
          fmt = f
          break
        end
      end
      if idx < 0 then
        ex.release()
        error("No audio track found in the selected file")
      end
      ex.selectTrack(idx)
      if job.preview and srcKey == "mainPath" and job.previewStartSec > 0 then
        ex.seekTo(math.floor(job.previewStartSec * 1000000), 0)
      end
      local codec = MediaCodec.createDecoderByType(tostring(fmt.getString("mime")))
      codec.configure(fmt, nil, nil, 0)
      codec.start()
      s.ex = ex
      s.codec = codec
      s.info = MediaCodec.BufferInfo()
      s.outs = FileOutputStream(job[pcmKey])
      s.fch = s.outs.getChannel()
      s.rate = fmt.getInteger("sample-rate")
      s.chn = fmt.getInteger("channel-count")
      s.inDone = false
      s.outDone = false
      s.written = 0
      return false
    end

    if not s.inDone then
      local ii = s.codec.dequeueInputBuffer(1000)
      if ii >= 0 then
        local ib = s.codec.getInputBuffer(ii)
        local n = s.ex.readSampleData(ib, 0)
        if n < 0 then
          s.codec.queueInputBuffer(ii, 0, 0, 0, 4)
          s.inDone = true
        else
          s.codec.queueInputBuffer(ii, 0, n, s.ex.getSampleTime(), 0)
          s.ex.advance()
        end
      end
    end
    local oi = s.codec.dequeueOutputBuffer(s.info, 1000)
    if oi >= 0 then
      local ob = s.codec.getOutputBuffer(oi)
      if s.info.size > 0 then
        s.fch.write(ob)
        s.written = s.written + s.info.size
      end
      s.codec.releaseOutputBuffer(oi, false)
      if math.floor(s.info.flags / 4) % 2 == 1 then s.outDone = true end
    elseif oi == -2 then
      local nf = s.codec.getOutputFormat()
      s.rate = nf.getInteger("sample-rate")
      s.chn = nf.getInteger("channel-count")
    end

    if job.preview and srcKey == "mainPath" and s.written >= job.previewSec * s.rate * s.chn * 2 then
      s.outDone = true
    end

    if s.outDone then
      s.codec.stop()
      s.codec.release()
      s.ex.release()
      s.fch.close()
      s.outs.close()
      job[outKey] = { rate = s.rate, ch = s.chn }
      return true
    end
    return false
  end
end

local function rmsOf(path, ch)
  local f = assert(io.open(path, "rb"))
  local size = f:seek("end")
  local block = 8192 * ch
  local sum, count = 0, 0
  local blocks = 40
  for b = 0, blocks - 1 do
    local pos = 0
    if size > block then
      pos = math.floor((size - block) * b / (blocks - 1))
      pos = math.floor(pos / (2 * ch)) * (2 * ch)
    elseif b > 0 then
      break
    end
    f:seek("set", pos)
    local data = f:read(block)
    if data and #data >= 2 then
      local n = math.floor(#data / 2)
      local vals = { string.unpack("<" .. string.rep("h", n), data) }
      for i = 1, n do
        local v = vals[i]
        if v > 300 or v < -300 then
          sum = sum + v * v
          count = count + 1
        end
      end
    end
  end
  f:close()
  if count == 0 then return 1000 end
  return math.sqrt(sum / count)
end

local function analyzeStage()
  return function()
    status("Analyzing loudness...")
    local mainRms = rmsOf(job.mainPcm, job.mainFmt.ch)
    local bgmRms = rmsOf(job.bgmPcm, job.bgmFmt.ch)
    local norm = mainRms / bgmRms
    if norm < 0.05 then norm = 0.05 end
    if norm > 5 then norm = 5 end
    job.norm = norm
    job.thr = math.max(500, mainRms * 0.25)
    return true
  end
end

local function vadStage()
  local s = {}
  local floor = math.floor
  return function()
    if not s.f then
      status("Detecting voice...")
      s.f = assert(io.open(job.mainPcm, "rb"))
      s.rate = job.mainFmt.rate
      local rc = 1 / (2 * math.pi * 300)
      local dt = 1 / s.rate
      s.a = rc / (rc + dt)
      s.flags = {}
      s.idx = 0
      s.floor = 300
      s.ref = 0
      s.run = 0
      s.inv = false
      s.k = job.sens or 1
      s.x1, s.y1, s.z1 = 0, 0, 0
      return false
    end
    local data = s.f:read(1024)
    if not data or #data < 2 then
      s.f:close()
      job.vad = s.flags
      return true
    end
    local n = floor(#data / 2)
    local t = { string.unpack("<" .. string.rep("h", n), data) }
    local a = s.a
    local x1, y1, z1 = s.x1, s.y1, s.z1
    local sum, peak = 0, 0
    for i = 1, n do
      local x = t[i]
      local y = a * (y1 + x - x1)
      local z = a * (z1 + y - y1)
      x1, y1, z1 = x, y, z
      sum = sum + z * z
      if z < 0 then z = -z end
      if z > peak then peak = z end
    end
    s.x1, s.y1, s.z1 = x1, y1, z1
    local rms = math.sqrt(sum / n)
    local crest = peak / (rms + 0.000001)
    local thr = math.max(900 * s.k, s.floor * 4 * s.k, s.ref * 0.2)
    if s.inv then thr = thr * 0.6 end
    local cand = rms > thr and crest < 9
    s.idx = s.idx + 1
    if cand then s.run = s.run + 1 else s.run = 0 end
    if s.run >= 8 then
      s.flags[s.idx] = true
      if s.run == 8 then
        for q = 1, 7 do
          if s.idx - q >= 1 then s.flags[s.idx - q] = true end
        end
      end
      if rms > s.ref and s.run < 250 then s.ref = rms end
    end
    s.inv = s.run >= 8
    s.ref = s.ref * 0.9995
    if not cand then
      if rms < s.floor then
        s.floor = rms
      else
        s.floor = math.min(rms, s.floor * 1.0017)
      end
    elseif s.run > 250 then
      s.floor = s.floor + (rms - s.floor) * 0.05
    end
    if s.floor < 20 then s.floor = 20 end
    if s.floor > 6000 then s.floor = 6000 end
    return false
  end
end

local function mixStage()
  local s = {}
  local floor = math.floor

  local function readBgm(startF, nF)
    local t = {}
    local filled = 0
    local pos = startF
    while filled < nF do
      if pos >= s.bgmFrames then
        if job.loop then pos = pos % s.bgmFrames else break end
      end
      local take = math.min(nF - filled, s.bgmFrames - pos)
      s.bf:seek("set", pos * s.ch2 * 2)
      local data = s.bf:read(take * s.ch2 * 2)
      if not data then break end
      local got = floor(#data / (2 * s.ch2))
      if got <= 0 then break end
      local vals = { string.unpack("<" .. string.rep("h", got * s.ch2), data) }
      local base = filled * s.ch2
      for k = 1, got * s.ch2 do t[base + k] = vals[k] end
      filled = filled + got
      pos = pos + got
    end
    return t
  end

  local function closeAll()
    s.mf:close()
    s.bf:close()
    s.of:close()
  end

  return function()
    if not s.mf then
      status(job.mixText .. "... 0%")
      s.rate = job.mainFmt.rate
      s.ch = job.mainFmt.ch
      s.rate2 = job.bgmFmt.rate
      s.ch2 = job.bgmFmt.ch
      s.mainFrames = floor(File(job.mainPcm).length() / (2 * s.ch))
      s.bgmFrames = floor(File(job.bgmPcm).length() / (2 * s.ch2))
      if s.mainFrames <= 0 then error("Main audio has no samples") end
      if s.bgmFrames <= 0 then error("Music file has no samples") end
      s.mf = assert(io.open(job.mainPcm, "rb"))
      s.bf = assert(io.open(job.bgmPcm, "rb"))
      s.of = assert(io.open(job.mixPcm, "wb"))
      s.N = 512
      s.hold = 0
      s.sil = 0
      s.off = floor((job.previewStartSec or 0) * s.rate)
      s.holdChunks = math.max(1, floor((job.rec and 0.22 or 0.16) * s.rate / 512))
      s.ratio = s.rate2 / s.rate
      s.gPrev = 1
      s.f0 = 0
      s.chunkNo = 0
      return false
    end

    if s.f0 >= s.mainFrames then
      closeAll()
      return true
    end

    local ch, ch2, N = s.ch, s.ch2, s.N
    local data = s.mf:read(N * ch * 2)
    if not data then
      closeAll()
      return true
    end
    local n = floor(#data / (2 * ch))
    if n <= 0 then
      closeAll()
      return true
    end
    local cnt = n * ch
    local mt = { string.unpack("<" .. string.rep("h", cnt), data) }

    local peak = 0
    local k = 1
    while k <= cnt do
      local v = mt[k]
      if v < 0 then v = -v end
      if v > peak then peak = v end
      k = k + 2
    end

    local speaking
    if job.rec then
      local ci = s.chunkNo + 1
      local fl = job.vad
      speaking = fl[ci] or fl[ci + 1] or fl[ci + 2] or false
    else
      speaking = peak > (job.thr or 500)
    end
    if job.duck and speaking then
      s.hold = s.holdChunks
    elseif s.hold > 0 then
      s.hold = s.hold - 1
    end
    if s.hold > 0 then s.sil = 0 else s.sil = s.sil + 1 end
    local lift = job.lift or 1
    local target = 1
    local coef = 0.35
    if job.duck then
      if s.hold > 0 then
        target = job.depth
      elseif lift > 1 and s.sil > 30 then
        target = lift
        coef = 0.08
      end
    end
    local gPrev = s.gPrev
    local g1
    if target < gPrev then
      g1 = target
    else
      g1 = gPrev + (target - gPrev) * coef
    end

    local f0 = s.f0
    local ratio = s.ratio
    local off = s.off
    local bs = floor((f0 + off) * ratio)
    local be = floor((f0 + n + off) * ratio)
    local bt = readBgm(bs, be - bs + 1)
    local mg = job.mainGain or 1
    local vol = job.vol * (job.norm or 1) * mg

    local downmix = job.rec and ch == 1 and ch2 >= 2
    local out = {}
    for i = 0, n - 1 do
      local g = (gPrev + (g1 - gPrev) * i / n) * vol
      local rel = floor((f0 + i + off) * ratio) - bs
      for c = 0, ch - 1 do
        local p = i * ch + c + 1
        local sv
        if downmix then
          sv = ((bt[rel * ch2 + 1] or 0) + (bt[rel * ch2 + 2] or 0)) / 2
        else
          local sc = (c < ch2) and c or 0
          sv = bt[rel * ch2 + sc + 1] or 0
        end
        local v = mt[p] * mg + sv * g
        if v > 28000 then
          local d = v - 28000
          v = 28000 + 4767 * d / (4767 + d)
        elseif v < -28000 then
          local d = -v - 28000
          v = -(28000 + 4767 * d / (4767 + d))
        end
        if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
        out[p] = floor(v)
      end
    end

    s.of:write(string.pack("<" .. string.rep("h", cnt), table.unpack(out, 1, cnt)))

    s.gPrev = g1
    s.f0 = f0 + n
    s.chunkNo = s.chunkNo + 1
    if s.chunkNo % 100 == 0 then
      status(job.mixText .. "... " .. floor(s.f0 * 100 / s.mainFrames) .. "%")
    end
    return false
  end
end

local function encodeStage()
  local s = {}
  return function()
    if not s.enc then
      status(job.saveText)
      local rate = job.mainFmt.rate
      local ch = job.mainFmt.ch
      if ch > 2 then error("More than 2 audio channels is not supported") end
      local fmt = MediaFormat.createAudioFormat("audio/mp4a-latm", rate, ch)
      fmt.setInteger("aac-profile", 2)
      fmt.setInteger("bitrate", 192000)
      fmt.setInteger("max-input-size", 65536)
      s.enc = MediaCodec.createEncoderByType("audio/mp4a-latm")
      s.enc.configure(fmt, nil, nil, 1)
      s.enc.start()
      s.rate = rate
      s.ch = ch

      s.muxer = MediaMuxer(job.out, 0)
      if job.hasVideo then
        s.vex = MediaExtractor()
        s.vex.setDataSource(job.mainPath)
        for i = 0, s.vex.getTrackCount() - 1 do
          local f = s.vex.getTrackFormat(i)
          if tostring(f.getString("mime")):sub(1, 6) == "video/" then
            s.vex.selectTrack(i)
            s.vfmt = f
            break
          end
        end
        if job.rotation ~= 0 then s.muxer.setOrientationHint(job.rotation) end
      end

      s.ins = FileInputStream(job.mixPcm)
      s.fch = s.ins.getChannel()
      s.info = MediaCodec.BufferInfo()
      s.aTrack = -1
      s.started = false
      s.inDone = false
      s.outDone = false
      s.totalBytes = 0
      s.vcopy = false
      return false
    end

    if s.vcopy then
      s.vbuf.clear()
      local n = s.vex.readSampleData(s.vbuf, 0)
      if n < 0 then
        s.vcopy = false
      else
        s.vbi.set(0, n, s.vex.getSampleTime(), s.vex.getSampleFlags())
        s.muxer.writeSampleData(s.vTrack, s.vbuf, s.vbi)
        s.vex.advance()
      end
      return false
    end

    if not s.inDone then
      local ii = s.enc.dequeueInputBuffer(1000)
      if ii >= 0 then
        local ib = s.enc.getInputBuffer(ii)
        ib.clear()
        local n = s.fch.read(ib)
        if n < 0 then
          s.enc.queueInputBuffer(ii, 0, 0, 0, 4)
          s.inDone = true
        else
          local pts = math.floor(s.totalBytes / (2 * s.ch) * 1000000 / s.rate)
          s.enc.queueInputBuffer(ii, 0, n, pts, 0)
          s.totalBytes = s.totalBytes + n
        end
      end
    end

    local oi = s.enc.dequeueOutputBuffer(s.info, 1000)
    if oi == -2 then
      s.aTrack = s.muxer.addTrack(s.enc.getOutputFormat())
      if s.vfmt then s.vTrack = s.muxer.addTrack(s.vfmt) end
      s.muxer.start()
      s.started = true
      if s.vfmt then
        local size = 4194304
        local ok, m = pcall(function() return s.vfmt.getInteger("max-input-size") end)
        if ok and m and m > 0 then size = m end
        s.vbuf = ByteBuffer.allocate(size)
        s.vbi = MediaCodec.BufferInfo()
        s.vcopy = true
      end
    elseif oi >= 0 then
      local ob = s.enc.getOutputBuffer(oi)
      local isConfig = math.floor(s.info.flags / 2) % 2 == 1
      if s.started and (not isConfig) and s.info.size > 0 then
        s.muxer.writeSampleData(s.aTrack, ob, s.info)
      end
      s.enc.releaseOutputBuffer(oi, false)
      if math.floor(s.info.flags / 4) % 2 == 1 then s.outDone = true end
    end

    if s.outDone then
      s.enc.stop()
      s.enc.release()
      if s.started then s.muxer.stop() end
      s.muxer.release()
      if s.vex then s.vex.release() end
      s.fch.close()
      s.ins.close()
      return true
    end
    return false
  end
end

local function cleanupStage()
  return function()
    File(job.mainPcm).delete()
    File(job.bgmPcm).delete()
    File(job.mixPcm).delete()
    return true
  end
end

local function keepScreen(on)
  pcall(function()
    local w = act.getWindow()
    if on then w.addFlags(128) else w.clearFlags(128) end
  end)
end

local function finishJob(ok, err)
  running = false
  keepScreen(false)
  pcall(function()
    if job then
      for _, k in ipairs({ "mainPcm", "bgmPcm", "mixPcm" }) do
        if job[k] then File(job[k]).delete() end
      end
      if not job.rec then
        if job.mainPath then File(job.mainPath).delete() end
        if job.bgmPath then File(job.bgmPath).delete() end
      end
    end
  end)
  if ok and job.preview then
    curLabel().setText("Preview ready")
    local pok, perr = pcall(playFile, job.out, false)
    if not pok then showError(perr) end
  elseif ok then
    resultIsVideo = job.hasVideo
    resultUri = nil
    resultPath = job.out
    local where = job.out
    local res, exErr = exportToDownloads(job.out, tostring(File(job.out).getName()))
    if res then
      where = res.where or where
      if res.uri then
        resultUri = res.uri
        resultPath = nil
        pcall(function() File(job.out).delete() end)
      elseif res.path then
        resultPath = res.path
        pcall(function() File(job.out).delete() end)
      end
      curLabel().setText("Done. Saved: " .. where)
    else
      curLabel().setText("Done. Saved in app folder: " .. where .. " (could not copy to Downloads: " .. tostring(exErr) .. ")")
    end
    if job.rec then
      vis(resultBox, 8)
      vis(R.recResultBox, 0)
    else
      vis(R.recResultBox, 8)
      vis(resultBox, 0)
    end
    toast("Done")
  else
    curLabel().setText("Failed")
    showError(err)
  end
end

local tick
tick = function()
  local start = os.clock()
  local ok, res = xpcall(function()
    while os.clock() - start < 0.025 do
      local fn = job.list[job.i]
      if not fn then return "done" end
      if fn() then job.i = job.i + 1 end
    end
    return "more"
  end, debug.traceback)
  if not ok then
    finishJob(false, res)
  elseif res == "done" then
    finishJob(true)
  else
    handler.postDelayed(Runnable({ run = tick }), 8)
  end
end

local function durationSec(path)
  local r = MediaMetadataRetriever()
  r.setDataSource(path)
  local d = tonumber(tostring(r.extractMetadata(9))) or 0
  r.release()
  return d / 1000
end

local function startJob(isPreview)
  if recording then toast("Stop the recording first") return end
  if running then toast("Already working, please wait") return end
  if not primary_file_uri then toast("Choose the main file first") return end
  if not secondary_file_uri then toast("Choose the music file first") return end
  stopVideoPreview()
  mainPath = copyToCache(primary_file_uri, "main_" .. sanitizeName(primary_file_name))
  bgmPath = copyToCache(secondary_file_uri, "bgm_" .. sanitizeName(secondary_file_name))

  local hasVideo, rotation = videoInfo(mainPath)
  local vol = (spVol.getSelectedItemPosition() + 1) * 10 / 100
  local duckIdx = spDuck.getSelectedItemPosition() + 1
  local depth = BG.mixDepth[duckIdx] or 0.35
  local lift = math.min(BG.mixLift[duckIdx] or 1.8, 2.0 / vol)
  if lift < 1 then lift = 1 end
  local mainGain = BG.mainGains[spMain.getSelectedItemPosition() + 1] or 1

  local out
  local previewSec, startSec = 0, 0
  if isPreview then
    out = tostring(File(cacheRoot(), "preview.m4a").getAbsolutePath())
    previewSec = BG.previewLens[spPrevLen.getSelectedItemPosition() + 1] or 30
    startSec = BG.previewStarts[spPrevStart.getSelectedItemPosition() + 1] or 0
    local total = durationSec(mainPath)
    if startSec > 0 and startSec + 5 > total then
      startSec = 0
      toast("File is short, preview will start from the beginning")
    end
    hasVideo = false
  else
    local base = tostring(File(mainPath).getName()):gsub("^main_", ""):gsub("%.[^%.]+$", "")
    local ext = hasVideo and ".mp4" or ".m4a"
    out = getDownloadPath(base .. "_bgm" .. ext)
  end

  local mainText = "Decoding main audio..."
  local mixText = "Mixing"
  local saveText = "Encoding and saving..."
  if isPreview then
    mainText = "Preparing preview..."
    mixText = "Mixing preview"
    saveText = "Saving preview..."
  elseif hasVideo then
    mainText = "Reading video..."
    mixText = "Adding music to video"
    saveText = "Saving video..."
  end

  job = {
    mainPath = mainPath,
    bgmPath = bgmPath,
    out = out,
    hasVideo = hasVideo,
    rotation = rotation,
    vol = vol,
    duck = cbDuck.isChecked(),
    depth = depth,
    lift = lift,
    mainGain = mainGain,
    loop = cbLoop.isChecked(),
    preview = isPreview,
    previewSec = previewSec,
    previewStartSec = startSec,
    mixText = mixText,
    saveText = saveText,
    i = 1
  }
  job.list = {
    prepStage(),
    decoderStage("mainPath", "mainPcm", "mainFmt", mainText),
    decoderStage("bgmPath", "bgmPcm", "bgmFmt", "Decoding music..."),
    analyzeStage(),
    mixStage(),
    encodeStage(),
    cleanupStage()
  }

  running = true
  if not isPreview then vis(resultBox, 8) end
  keepScreen(true)
  status("Starting...")
  handler.post(Runnable({ run = tick }))
end

local function contentUriFor(path, isVideo)
  local cls = isVideo and "android.provider.MediaStore$Video$Media" or "android.provider.MediaStore$Audio$Media"
  local base = luajava.bindClass(cls).EXTERNAL_CONTENT_URI
  local c = act.getContentResolver().query(base, strArray({ "_id" }), "_data=?", strArray({ path }), nil)
  local uri = nil
  if c then
    if c.moveToFirst() then
      uri = ContentUris.withAppendedId(base, c.getLong(0))
    end
    c.close()
  end
  return uri
end

playFile = function(path, isVideo, uri)
  if uri == nil and (not path or not File(path).exists()) then error("File not found") end
  local layout = LinearLayout(act)
  layout.setOrientation(1)
  layout.setPadding(16, 16, 16, 16)
  local vv = VideoView(act)
  layout.addView(vv, LinearLayout.LayoutParams(-1, isVideo and 700 or 120))
  vv.setOnPreparedListener(MediaPlayer.OnPreparedListener({
    onPrepared = function(mp) vv.start() end
  }))
  if uri ~= nil then vv.setVideoURI(uri) else vv.setVideoPath(path) end

  local btnPause = Button(act)
  btnPause.setText("Pause")
  layout.addView(btnPause)
  btnPause.setOnClickListener(View.OnClickListener({ onClick = safe(function()
    if vv.isPlaying() then
      vv.pause()
      btnPause.setText("Resume")
    else
      vv.start()
      btnPause.setText("Pause")
    end
  end) }))

  local btnBack = Button(act)
  btnBack.setText("Back 10 seconds")
  layout.addView(btnBack)
  btnBack.setOnClickListener(View.OnClickListener({ onClick = safe(function()
    local t = vv.getCurrentPosition() - 10000
    if t < 0 then t = 0 end
    vv.seekTo(t)
  end) }))

  local btnFwd = Button(act)
  btnFwd.setText("Forward 10 seconds")
  layout.addView(btnFwd)
  btnFwd.setOnClickListener(View.OnClickListener({ onClick = safe(function()
    vv.seekTo(vv.getCurrentPosition() + 10000)
  end) }))

  local b = AlertDialog.Builder(act)
  b.setTitle("Player")
  b.setView(layout)
  b.setNegativeButton("Close", nil)
  b.setOnDismissListener(DialogInterface.OnDismissListener({
    onDismiss = function()
      pcall(function() vv.stopPlayback() end)
    end
  }))
  b.show()
end

local function shareFile()
  local path = resultPath
  local uri = resultUri
  if uri == nil then
    if not path or not File(path).exists() then error("File not found") end
    pcall(function() uri = contentUriFor(path, resultIsVideo) end)
    if uri == nil then
      pcall(function() luajava.bindClass("android.os.StrictMode").disableDeathOnFileUriExposure() end)
      uri = Uri.fromFile(File(path))
    end
  end
  local i = Intent(Intent.ACTION_SEND)
  i.setType(resultIsVideo and "video/mp4" or "audio/mp4")
  i.putExtra(Intent.EXTRA_STREAM, uri)
  i.addFlags(1)
  act.startActivity(Intent.createChooser(i, "Share"))
end

local function deleteFile(box, label)
  local path = resultPath
  local delUri = resultUri
  local b = AlertDialog.Builder(act)
  b.setTitle("Delete file")
  b.setMessage("Delete this file permanently?\n" .. tostring(path or "the saved file"))
  b.setPositiveButton("Delete", DialogInterface.OnClickListener({
    onClick = safe(function()
      local uri = delUri
      if uri == nil and path then
        pcall(function() uri = contentUriFor(path, resultIsVideo) end)
      end
      if path then File(path).delete() end
      if uri ~= nil then
        pcall(function() act.getContentResolver().delete(uri, nil, nil) end)
      end
      box.setVisibility(8)
      label.setText("File deleted")
      toast("Deleted")
    end)
  }))
  b.setNegativeButton("Cancel", nil)
  b.show()
end

local function makeResultBox(label)
  local box = LinearLayout(act)
  box.setOrientation(1)
  local bp = Button(act)
  bp.setText("Play")
  box.addView(bp)
  local bs = Button(act)
  bs.setText("Share")
  box.addView(bs)
  local bd = Button(act)
  bd.setText("Delete")
  box.addView(bd)
  box.setVisibility(8)
  bp.setOnClickListener(View.OnClickListener({ onClick = safe(function() playFile(resultPath, resultIsVideo, resultUri) end) }))
  bs.setOnClickListener(View.OnClickListener({ onClick = safe(shareFile) }))
  bd.setOnClickListener(View.OnClickListener({ onClick = safe(function() deleteFile(box, label) end) }))
  return box
end

local function usePcmStage()
  return function()
    job.mainPcm = job.recPcm
    job.mainFmt = { rate = job.recRate, ch = 1 }
    return true
  end
end

local rec = nil
local stopRecording

local function setRecButtons(isRec)
  R.btnToggle.setText(isRec and "Stop Recording" or "Start Recording")
end

local function writeChunk(n)
  rec.bb.clear()
  rec.bb.asShortBuffer().put(rec.arr, 0, n)
  rec.bb.limit(n * 2)
  rec.fch.write(rec.bb)
  rec.total = rec.total + n
end

local function startRecordingMix(r)
  local out = getDownloadPath("Recording_" .. os.date("%Y%m%d_%H%M%S") .. ".m4a")
  job = {
    rec = true,
    bgmPath = r.bgmPath,
    recPcm = r.pcm,
    recRate = r.rate,
    sens = r.sens,
    out = out,
    hasVideo = false,
    rotation = 0,
    vol = r.vol,
    duck = r.duck,
    depth = r.depth,
    mainGain = r.voiceGain,
    loop = r.loop,
    preview = false,
    previewSec = 0,
    previewStartSec = 0,
    mixText = "Mixing recording",
    saveText = "Saving recording...",
    i = 1
  }
  job.list = {
    prepStage(),
    usePcmStage(),
    decoderStage("bgmPath", "bgmPcm", "bgmFmt", "Decoding music..."),
    analyzeStage(),
    vadStage(),
    mixStage(),
    encodeStage(),
    cleanupStage()
  }
  running = true
  vis(R.recResultBox, 8)
  keepScreen(true)
  status("Starting...")
  handler.post(Runnable({ run = tick }))
end

local recTick
recTick = function()
  if not rec or not rec.active then return end
  local ok, err = pcall(function()
    local n = rec.ar.read(rec.arr, 0, rec.chunk, 1)
    if n < 0 then error("Microphone read error: " .. tostring(n)) end
    if n > 0 then
      writeChunk(n)
      local ra = rec.a
      local x1, y1, z1 = rec.x1, rec.y1, rec.z1
      local sum, cntv, peak = 0, 0, 0
      local k = 0
      while k < n do
        local x = rec.arr[k]
        local y = ra * (y1 + x - x1)
        local z = ra * (z1 + y - y1)
        x1, y1, z1 = x, y, z
        sum = sum + z * z
        cntv = cntv + 1
        if z < 0 then z = -z end
        if z > peak then peak = z end
        k = k + 4
      end
      rec.x1, rec.y1, rec.z1 = x1, y1, z1
      local rms = math.sqrt(sum / cntv)
      local crest = peak / (rms + 0.000001)
      local dtSec = n / rec.rate
      local sk = rec.sens
      rec.gs = rec.gs + (rec.g - rec.gs) * 0.15
      local thr = math.max(900 * sk, rec.floor * rec.gs * 4 * sk, rec.speechRef * 0.2)
      if rec.hold > 0 then thr = thr * 0.6 end
      local cand = rms > thr and crest < 9
      if cand then rec.run = rec.run + dtSec else rec.run = 0 end
      local confirmed = rec.run >= 0.09
      if confirmed and rec.run < 3 and rms > rec.speechRef then rec.speechRef = rms end
      rec.speechRef = rec.speechRef * 0.9995
      if not cand then
        if rec.gs > 0.95 then
          if rms < rec.floor then
            rec.floor = rms
          else
            rec.floor = math.min(rms, rec.floor * 1.003)
          end
        end
      elseif rec.run > 5 then
        rec.floor = rec.floor + (rms / math.max(rec.gs, 0.05) - rec.floor) * 0.05
      end
      if rec.floor < 20 then rec.floor = 20 end
      if rec.floor > 6000 then rec.floor = 6000 end
      if rec.duck then
        if confirmed then
          rec.hold = 0.22
        elseif rec.hold > 0 then
          rec.hold = rec.hold - dtSec
        end
        local target = 1
        if rec.hold > 0 then target = rec.depth end
        if target < rec.g then
          rec.g = target
        else
          rec.g = rec.g + (target - rec.g) * 0.35
        end
      end
      local gv = rec.g * rec.vol
      rec.mp.setVolume(gv, gv)
      rec.ticks = rec.ticks + 1
      if rec.ticks % 50 == 0 then
        local sec = math.floor(rec.total / rec.rate)
        R.lblStatus.setText(string.format("Recording... %02d:%02d", math.floor(sec / 60), sec % 60))
      end
    end
  end)
  if not ok then
    stopRecording(true)
    showError(err)
  else
    handler.postDelayed(Runnable({ run = recTick }), 20)
  end
end

stopRecording = function(abort)
  if not rec then return end
  local r = rec
  r.active = false
  if not r.started then
    pcall(function() r.mp.release() end)
    pcall(function() r.ar.release() end)
    pcall(function()
      r.fch.close()
      r.outs.close()
    end)
    File(r.pcm).delete()
    rec = nil
    recording = false
    setRecButtons(false)
    keepScreen(false)
    R.lblStatus.setText("Recording cancelled")
    return
  end
  pcall(function() r.mp.stop() end)
  pcall(function() r.mp.release() end)
  pcall(function()
    r.ar.stop()
    for i = 1, 30 do
      local n = r.ar.read(r.arr, 0, r.chunk, 1)
      if n <= 0 then break end
      writeChunk(n)
    end
  end)
  pcall(function() r.ar.release() end)
  pcall(function()
    r.fch.close()
    r.outs.close()
  end)
  rec = nil
  recording = false
  setRecButtons(false)
  keepScreen(false)
  if abort then
    R.lblStatus.setText("Recording stopped because of an error")
    return
  end
  if r.total < r.rate * 0.5 then
    R.lblStatus.setText("Recording was too short")
    toast("Recording was too short")
    File(r.pcm).delete()
    return
  end
  startRecordingMix(r)
end

local function startRecording()
  if running or recording then toast("Please wait, another task is running") return end
  if not secondary_file_uri then toast("Choose the recording music first") return end
  if R.bgmSrc ~= tostring(secondary_file_uri) or not R.bgmPath or not File(R.bgmPath).exists() then
    R.bgmPath = copyToCache(secondary_file_uri, "recbgm_" .. sanitizeName(secondary_file_name))
    R.bgmSrc = tostring(secondary_file_uri)
  end
  if act.checkSelfPermission("android.permission.RECORD_AUDIO") ~= 0 then
    act.requestPermissions(strArray({ "android.permission.RECORD_AUDIO" }), 88)
    toast("Allow the microphone permission, then press Start Recording again")
    return
  end

  local rate = 44100
  local minBuf = AudioRecord.getMinBufferSize(rate, 16, 2)
  if minBuf < 0 then error("Microphone is not available (code " .. tostring(minBuf) .. ")") end
  local bufSize = math.max(minBuf * 4, rate * 2)
  local ar = AudioRecord(1, rate, 16, 2, bufSize)
  if ar.getState() ~= 1 then
    ar.release()
    error("Microphone could not be started. Another app may be using it.")
  end

  local loop = R.cbLoop.isChecked()
  local mp = MediaPlayer()
  local okmp, errmp = pcall(function()
    mp.setDataSource(R.bgmPath)
    mp.setLooping(loop)
    mp.prepare()
  end)
  if not okmp then
    pcall(function() mp.release() end)
    ar.release()
    error(errmp)
  end

  local pcm = tostring(File(cacheRoot(), "rec_mic.pcm").getAbsolutePath())
  local outs = FileOutputStream(pcm)
  local chunk = 4096
  local vol = (R.spVol.getSelectedItemPosition() + 1) * 10 / 100

  rec = {
    ar = ar,
    mp = mp,
    outs = outs,
    fch = outs.getChannel(),
    pcm = pcm,
    rate = rate,
    chunk = chunk,
    arr = newArray("java.lang.Short", chunk),
    bb = ByteBuffer.allocate(chunk * 2).order(ByteOrder.LITTLE_ENDIAN),
    bgmPath = R.bgmPath,
    vol = vol,
    duck = R.cbDuck.isChecked(),
    depth = BG.duckGain[R.spDuck.getSelectedItemPosition() + 1] or 0.2,
    voiceGain = BG.mainGains[R.spMain.getSelectedItemPosition() + 1] or 1,
    loop = loop,
    g = 1,
    hold = 0,
    level = 0,
    total = 0,
    ticks = 0,
    x1 = 0,
    y1 = 0,
    z1 = 0,
    a = 0,
    floor = 300,
    gs = 1,
    sens = BG.sensVals[R.spSens.getSelectedItemPosition() + 1] or 1,
    speechRef = 0,
    run = 0,
    started = false,
    active = true
  }
  do
    local rc = 1 / (2 * math.pi * 300)
    local dt = 4 / rate
    rec.a = rc / (rc + dt)
  end

  mp.setVolume(vol, vol)
  recording = true
  keepScreen(true)
  vis(R.recResultBox, 8)
  setRecButtons(true)
  R.lblStatus.setText("Starting recording...")
  local me = rec
  handler.postDelayed(Runnable({ run = function()
    if rec ~= me or not me.active then return end
    local ok, err = pcall(function()
      me.ar.startRecording()
      me.mp.start()
      me.started = true
    end)
    if not ok then
      stopRecording(true)
      showError(err)
      return
    end
    R.lblStatus.setText("Recording... 00:00")
    handler.postDelayed(Runnable({ run = recTick }), 20)
  end }), 1200)
end

function onRequestPermissionsResult(req, perms, results)
  pcall(function()
    if req == 88 then
      if results[0] == 0 then
        toast("Microphone allowed. Press Start Recording")
      else
        toast("Microphone permission was denied")
      end
    end
  end)
end























local avPd = nil
local avWake = nil
local avLastNotifPct = -1
local avPaused = false

local function avNotify(title, text, pct, ongoing)
    pcall(function()
        local nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE)
        local b
        if SDK >= 26 then
            local ch = luajava.newInstance("android.app.NotificationChannel", "av_progress", "Processing", 2)
            nm.createNotificationChannel(ch)
            b = luajava.newInstance("android.app.Notification$Builder", ctx, "av_progress")
        else
            b = luajava.newInstance("android.app.Notification$Builder", ctx)
        end
        if ongoing then
            b.setSmallIcon(android.R.drawable.stat_sys_download)
        else
            b.setSmallIcon(android.R.drawable.stat_sys_download_done)
            b.setAutoCancel(true)
        end
        b.setContentTitle(title)
        b.setContentText(text)
        b.setOngoing(ongoing)
        b.setOnlyAlertOnce(true)
        if pct then b.setProgress(100, pct, false) end
        pcall(function()
            local intent = ctx.getPackageManager().getLaunchIntentForPackage(ctx.getPackageName())
            local pi = PendingIntent.getActivity(ctx, 0, intent, 67108864)
            b.setContentIntent(pi)
        end)
        nm.notify(4101, b.build())
    end)
end

local function avNotifyCancel()
    pcall(function()
        local nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE)
        nm.cancel(4101)
    end)
end

local function avWakeOn()
    pcall(function()
        local pm = ctx.getSystemService(Context.POWER_SERVICE)
        avWake = pm.newWakeLock(1, "AudioVideoEditor:work")
        avWake.acquire(7200000)
    end)
end

local function avWakeOff()
    pcall(function()
        if avWake ~= nil and avWake.isHeld() then avWake.release() end
    end)
    avWake = nil
end

local avLastMsgPct = -100
function avProgress(p)
    -- the spoken/visible message changes only every 5 percent, so the screen reader can keep up
    if p - avLastMsgPct >= 5 or p >= 99 or p < avLastMsgPct then
        avLastMsgPct = p
        pcall(function()
            if avPd then avPd.setMessage("Working... " .. p .. " percent") end
        end)
    end
    if p ~= avLastNotifPct and (p % 2 == 0 or p >= 98) then
        avLastNotifPct = p
        avNotify("Audio Video Editor", "Working... " .. p .. " percent", p, true)
    end
end

function avDone(success, errorMsg, savedWhere)
    local pd = avPd
    avPd = nil
    pcall(function() if pd then pd.dismiss() end end)
    pcall(function() keepScreen(false) end)
    avWakeOff()
    errorMsg = tostring(errorMsg or "")
    if success then
        avNotify("Audio Video Editor", "Finished. Open the app to see where the file was saved.", nil, false)
        prefs.edit().putString("pending_completion_details", "Saved in " .. tostring(savedWhere)).commit()
        if avPaused then return end
        Toast.makeText(ctx, "Process has been successfully completed", Toast.LENGTH_LONG).show()
        checkPendingCompletionDialog()
    else
        if errorMsg:find("Cancelled by user") then
            avNotifyCancel()
            Toast.makeText(ctx, "Cancelled", Toast.LENGTH_SHORT).show()
        else
            avNotify("Audio Video Editor", "The process stopped because of an error. Open the app for details.", nil, false)
            local msg = "File formats mismatch or Error: " .. errorMsg
            if avPaused then
                prefs.edit().putString("pending_error", msg).commit()
            else
                showError("Processing Error", msg)
            end
        end
    end
end

function onPause()
    avPaused = true
end

function onResume()
    avPaused = false
    pcall(checkPendingCompletionDialog)
    pcall(function()
        local e = prefs.getString("pending_error", nil)
        if e then
            prefs.edit().remove("pending_error").commit()
            showError("Processing Error", e)
        end
    end)
end

local function avSerialize(t)
    local parts = {}
    for k, v in pairs(t) do
        local tv = type(v)
        if tv == "string" then
            parts[#parts + 1] = string.format("[%q]=%q", k, v)
        elseif tv == "number" or tv == "boolean" then
            parts[#parts + 1] = string.format("[%q]=%s", k, tostring(v))
        elseif tv == "table" then
            local items = {}
            for _, x in ipairs(v) do items[#items + 1] = string.format("%q", tostring(x)) end
            parts[#parts + 1] = string.format("[%q]={%s}", k, table.concat(items, ","))
        end
    end
    return "return {" .. table.concat(parts, ",") .. "}"
end

local function avWorker(ctxObj, optsStr)
  require "import"
  import "android.media.*"
  import "java.io.*"
  import "java.nio.ByteBuffer"
  import "java.nio.ByteOrder"
  import "android.net.Uri"
  import "android.content.ContentValues"
  import "android.os.Environment"
  import "java.text.SimpleDateFormat"
  import "java.util.Date"
  import "java.lang.Thread"

  -- slightly lower priority: the phone and the screen reader stay smooth while this works
  pcall(function() luajava.bindClass("android.os.Process").setThreadPriority(6) end)
  local ctx = ctxObj
  if type(ctx) ~= "userdata" then ctx = activity end
  local act = ctx
  local P = load(optsStr)()
  local OP = P.op
  local SDK = P.sdk or 21
  local primary_file_uri = nil
  if P.primary then primary_file_uri = Uri.parse(P.primary) end
  local secondary_file_uri = nil
  if P.secondary then secondary_file_uri = Uri.parse(P.secondary) end
  local primary_file_duration = P.duration or 0
  local primary_file_size = P.size or 0
  local compQ, optQ, opt2Q = P.compQ or 1, P.optQ or 0, P.opt2Q or 0
  local splitMode, splitParts, splitTimeMs = P.splitMode or 0, P.splitParts or 2, P.splitTimeMs or 0
  local fxStartMs, fxEndMs = P.fxStartMs or 0, P.fxEndMs
  local customSpeed, customScale = P.customSpeed, P.customScale
  local joinSecond = P.joinSecond or false
  local merge_list = {}
  for _, u in ipairs(P.mergeUris or {}) do merge_list[#merge_list + 1] = { uri = Uri.parse(u) } end

  local cancelTick = 0
  local function checkCancel()
    cancelTick = cancelTick + 1
    if cancelTick % 8 ~= 0 then return end
    if P.cancelFlag then
      local f = io.open(P.cancelFlag, "r")
      if f then
        f:close()
        error("Cancelled by user")
      end
    end
  end

  local function flagIs(flags, bit)
    return math.floor(flags / bit) % 2 == 1
  end

  local function sanitizeName(name)
      if not name then return "" end
      local n = tostring(name):gsub('[\\/:*?"<>|]', "_")
      return n ~= "" and n or "media_file"
  end

  local function getMediaDuration(uri)
      local dur = 0
      pcall(function()
          local mp = MediaPlayer()
          mp.setDataSource(ctx, uri)
          mp.prepare()
          dur = mp.getDuration()
          mp.release()
      end)
      return dur
  end

  local function getDownloadPath(filename)
      local base = nil
      pcall(function() base = ctx.getExternalFilesDir(nil) end)
      if base == nil then base = ctx.getFilesDir() end
      local folder = File(tostring(base.getAbsolutePath()), "output")
      if not folder.exists() then folder.mkdirs() end
      return tostring(folder.getAbsolutePath()) .. "/" .. sanitizeName(filename)
  end

  local function getRotation(uri)
      local r = 0
      pcall(function()
          local mmr = MediaMetadataRetriever()
          mmr.setDataSource(ctx, uri)
          r = tonumber(mmr.extractMetadata(24)) or 0
          mmr.release()
      end)
      return r
  end

  local function newMuxer(path)
      local m = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
      pcall(function()
          local r = getRotation(primary_file_uri)
          if r ~= 0 then m.setOrientationHint(r) end
      end)
      return m
  end

  local function copySingleTrack(pfd, outPath, prefix)
      local extractor = MediaExtractor()
      extractor.setDataSource(pfd.getFileDescriptor())
      local track = -1
      local format = nil
      for i = 0, extractor.getTrackCount() - 1 do
          local f = extractor.getTrackFormat(i)
          if tostring(f.getString(MediaFormat.KEY_MIME)):find(prefix) then
              track = i
              format = f
              break
          end
      end
      if track == -1 then error("No " .. prefix .. " track found") end
      extractor.selectTrack(track)

      local muxer = newMuxer(outPath)
      local idx = muxer.addTrack(format)
      muxer.start()

      local buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
      local bufferInfo = MediaCodec.BufferInfo()
      while true do
          bufferInfo.size = extractor.readSampleData(buffer, 0)
          if bufferInfo.size < 0 then break end
          bufferInfo.offset = 0
          bufferInfo.presentationTimeUs = extractor.getSampleTime()
          bufferInfo.flags = extractor.getSampleFlags()
          muxer.writeSampleData(idx, buffer, bufferInfo)
          extractor.advance()
      end
      muxer.stop()
      muxer.release()
      extractor.release()
      pfd.close()
  end

  local function newArray(typeName, n)
    local Array = luajava.bindClass("java.lang.reflect.Array")
    local T = luajava.bindClass(typeName)
    return Array.newInstance(T.TYPE, n)
  end

  local function strArray(list)
    local Array = luajava.bindClass("java.lang.reflect.Array")
    local Class = luajava.bindClass("java.lang.Class")
    local arr = Array.newInstance(Class.forName("java.lang.String"), #list)
    for i, v in ipairs(list) do arr[i - 1] = v end
    return arr
  end

  local function copyStream(ins, outs)
    local buf = newArray("java.lang.Byte", 65536)
    while true do
      local n = ins.read(buf)
      if n < 0 then break end
      outs.write(buf, 0, n)
    end
  end

  local function cacheRoot()
    local d = nil
    pcall(function() d = act.getExternalCacheDir() end)
    if d == nil then pcall(function() d = act.getCacheDir() end) end
    if d == nil then error("Could not get a cache folder") end
    local f = File(tostring(d), "bgm")
    f.mkdirs()
    return f
  end

  local function tmpFile(name)
      return tostring(File(cacheRoot(), name).getAbsolutePath())
  end

  local function exportToDownloads(srcPath, displayName)
    local lower = tostring(displayName):lower()
    local mime = lower:match("%.mp4$") and "video/mp4" or (lower:match("%.wav$") and "audio/x-wav" or "audio/mp4")
    local result = {}
    local ok, err = pcall(function()
      if SDK >= 29 then
        local Dl = luajava.bindClass("android.provider.MediaStore$Downloads")
        local values = ContentValues()
        values.put("_display_name", tostring(displayName))
        values.put("mime_type", mime)
        values.put("relative_path", "Download/Audio Video Editor")
        local resolver = ctx.getContentResolver()
        local uri = resolver.insert(Dl.EXTERNAL_CONTENT_URI, values)
        if uri == nil then error("Could not create the file in Downloads") end
        local ins = FileInputStream(srcPath)
        local outs = resolver.openOutputStream(uri)
        copyStream(ins, outs)
        outs.close()
        ins.close()
        result.uri = uri
        result.where = "Downloads/Audio Video Editor/" .. tostring(displayName)
      else
        local dir = File(Environment.getExternalStoragePublicDirectory("Download"), "Audio Video Editor")
        if not dir.exists() then dir.mkdirs() end
        if not (dir.exists() and dir.canWrite()) then error("Downloads folder is not writable") end
        local dest = File(dir, tostring(displayName))
        if dest.exists() then
          dest = File(dir, os.time() .. "_" .. tostring(displayName))
        end
        local ins = FileInputStream(srcPath)
        local outs = FileOutputStream(dest)
        copyStream(ins, outs)
        outs.close()
        ins.close()
        result.path = tostring(dest.getAbsolutePath())
        result.where = result.path
        pcall(function()
          MediaScannerConnection.scanFile(ctx, strArray({ result.path }), strArray({ mime }), nil)
        end)
      end
    end)
    if not ok then return nil, tostring(err) end
    return result
  end

  local function reversePcmFile(inPath, outPath, ch)
      local frame = (ch == 1) and 2 or 4
      local chunk = 1048576
      local total = File(inPath).length()
      local ins = FileInputStream(inPath)
      local ich = ins.getChannel()
      local outs = FileOutputStream(outPath)
      local och = outs.getChannel()
      local ISO = luajava.bindClass("java.nio.charset.Charset").forName("ISO-8859-1")
      local SB = luajava.bindClass("java.lang.StringBuilder")
      local CB = luajava.bindClass("java.nio.CharBuffer")
      local pos = total
      local ok, err = pcall(function()
          while pos > 0 do
              checkCancel()
              local n = chunk
              if pos < n then n = pos end
              n = n - (n % frame)
              if n <= 0 then break end
              pos = pos - n

              local src = ByteBuffer.allocate(n)
              local got = 0
              while got < n do
                  local r = ich.read(src, pos + got)
                  if r < 0 then break end
                  got = got + r
              end
              src.rewind()
              src.order(ByteOrder.LITTLE_ENDIAN)

              local swapped = ByteBuffer.allocate(n)
              swapped.order(ByteOrder.BIG_ENDIAN)
              if frame == 4 then
                  swapped.asIntBuffer().put(src.asIntBuffer())
              else
                  swapped.asShortBuffer().put(src.asShortBuffer())
              end
              swapped.rewind()

              local sb = SB()
              sb.append(ISO.decode(swapped))
              sb.reverse()
              local rev = ISO.encode(CB.wrap(sb))
              och.write(rev)
          end
      end)
      pcall(function() och.close() end)
      pcall(function() outs.close() end)
      pcall(function() ich.close() end)
      pcall(function() ins.close() end)
      if not ok then error(err, 0) end
  end

  local function compressAudioFile(pfd, outPath, bitrate, onProgress, durationMs, opts)
      opts = opts or {}
      local revPath = nil
      local ex = MediaExtractor()
      local pcmPath = tmpFile("cmp_" .. os.time() .. ".pcm")
      local codec, enc, muxer, outs, fch, ins, ich = nil, nil, nil, nil, nil, nil, nil
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          local idx, fmt = -1, nil
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "audio/" then
                  idx = i
                  fmt = f
                  break
              end
          end
          if idx < 0 then error("No audio track found in this file") end
          ex.selectTrack(idx)
          local mime = tostring(fmt.getString("mime"))
          local rate = fmt.getInteger("sample-rate")
          local ch = fmt.getInteger("channel-count")
          local durUs = (durationMs or 0) * 1000

          outs = FileOutputStream(pcmPath)
          fch = outs.getChannel()
          local info = MediaCodec.BufferInfo()

          if mime == "audio/raw" then
              local buf = ByteBuffer.allocateDirect(262144)
              while true do
                  checkCancel()
                  buf.clear()
                  local n = ex.readSampleData(buf, 0)
                  if n < 0 then break end
                  buf.position(0)
                  buf.limit(n)
                  fch.write(buf)
                  local t = ex.getSampleTime()
                  ex.advance()
                  if durUs > 0 and t > 0 and onProgress then onProgress(t * 50 / durUs) end
              end
          else
              codec = MediaCodec.createDecoderByType(mime)
              configureCodecWithoutSurface(codec, fmt, 0)
              codec.start()
              local inDone, outDone = false, false
              while not outDone do
                  checkCancel()
                  if not inDone then
                      local ii = codec.dequeueInputBuffer(1000)
                      if ii >= 0 then
                          local ib = codec.getInputBuffer(ii)
                          if ib == nil then
                              codec.queueInputBuffer(ii, 0, 0, 0, 0)       -- no buffer yet: give it back and try again
                          else
                              local n = ex.readSampleData(ib, 0)
                              if n < 0 then
                                  codec.queueInputBuffer(ii, 0, 0, 0, 4)
                                  inDone = true
                              else
                                  codec.queueInputBuffer(ii, 0, n, ex.getSampleTime(), 0)
                                  ex.advance()
                              end
                          end
                      end
                  end
                  local oi = codec.dequeueOutputBuffer(info, 1000)
                  if oi >= 0 then
                      local ob = codec.getOutputBuffer(oi)
                      if info.size > 0 then fch.write(ob) end
                      codec.releaseOutputBuffer(oi, false)
                      if flagIs(info.flags, 4) then outDone = true end
                      if durUs > 0 and onProgress then onProgress(info.presentationTimeUs * 50 / durUs) end
                  elseif oi == -2 then
                      local nf = codec.getOutputFormat()
                      rate = nf.getInteger("sample-rate")
                      ch = nf.getInteger("channel-count")
                  end
              end
              codec.stop()
              codec.release()
              codec = nil
          end
          fch.close()
          outs.close()

          if ch > 2 then error("More than 2 audio channels is not supported") end
          if rate > 48000 then error("Sample rate above 48000 Hz is not supported") end

          local encPcm = pcmPath
          if opts.reverse then
              if File(pcmPath).length() <= 0 then error("No audio could be decoded from this file") end
              revPath = pcmPath .. ".rev"
              reversePcmFile(pcmPath, revPath, ch)
              encPcm = revPath
          end

          local encRate = rate
          if opts.rateScale then
              encRate = math.floor(rate * opts.rateScale + 0.5)
              local okRates = { [8000] = true, [11025] = true, [12000] = true, [16000] = true, [22050] = true,
                  [24000] = true, [32000] = true, [44100] = true, [48000] = true }
              if not okRates[encRate] then
                  error("The audio of this file (" .. rate .. " Hz) cannot be slowed to this speed. Choose Half speed, or remove the audio.")
              end
          end

          local pcmSize = File(encPcm).length()
          if pcmSize <= 0 then error("No audio could be decoded from this file") end

          local br = bitrate
          if ch == 1 then br = math.floor(bitrate / 2) end
          local ef = MediaFormat.createAudioFormat("audio/mp4a-latm", encRate, ch)
          ef.setInteger("aac-profile", 2)
          ef.setInteger("bitrate", br)
          ef.setInteger("max-input-size", 65536)
          enc = MediaCodec.createEncoderByType("audio/mp4a-latm")
          enc.configure(ef, nil, nil, 1)
          enc.start()

          muxer = MediaMuxer(outPath, 0)
          ins = FileInputStream(encPcm)
          ich = ins.getChannel()

          local totalBytes = 0
          local started, aTrack = false, -1
          local inDone, outDone = false, false
          while not outDone do
              checkCancel()
              if not inDone then
                  local ii = enc.dequeueInputBuffer(1000)
                  if ii >= 0 then
                      local ib = enc.getInputBuffer(ii)
                      ib.clear()
                      local n = ich.read(ib)
                      if n < 0 then
                          enc.queueInputBuffer(ii, 0, 0, 0, 4)
                          inDone = true
                      else
                          local pts = math.floor(totalBytes / (2 * ch) * 1000000 / encRate)
                          enc.queueInputBuffer(ii, 0, n, pts, 0)
                          totalBytes = totalBytes + n
                      end
                  end
              end
              local oi = enc.dequeueOutputBuffer(info, 1000)
              if oi == -2 then
                  aTrack = muxer.addTrack(enc.getOutputFormat())
                  muxer.start()
                  started = true
              elseif oi >= 0 then
                  local ob = enc.getOutputBuffer(oi)
                  local isConfig = flagIs(info.flags, 2)
                  if started and (not isConfig) and info.size > 0 then
                      muxer.writeSampleData(aTrack, ob, info)
                  end
                  enc.releaseOutputBuffer(oi, false)
                  if flagIs(info.flags, 4) then outDone = true end
                  if onProgress then onProgress(50 + totalBytes * 50 / pcmSize) end
              end
          end
          enc.stop()
          enc.release()
          enc = nil
          if started then muxer.stop() end
          muxer.release()
          muxer = nil
          ins.close()
          ins = nil
      end)

      pcall(function() if codec then codec.stop() end end)
      pcall(function() if codec then codec.release() end end)
      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() ex.release() end)
      pcall(function() if fch then fch.close() end end)
      pcall(function() if outs then outs.close() end end)
      pcall(function() if ins then ins.close() end end)
      pcall(function() File(pcmPath).delete() end)
      pcall(function() if revPath then File(revPath).delete() end end)
      pcall(function() pfd.close() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function compressVideoOnly(pfd, tmpPath, quality, onProgress, durationMs)
      local ex = MediaExtractor()
      local dec, enc, muxer, surface = nil, nil, nil, nil
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          local vIdx, vFmt = -1, nil
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "video/" then
                  vIdx = i
                  vFmt = f
                  break
              end
          end
          if vIdx < 0 then error("No video track found in this file") end
          ex.selectTrack(vIdx)
          local vmime = tostring(vFmt.getString("mime"))
          local w = vFmt.getInteger("width")
          local h = vFmt.getInteger("height")

          local fps = 30
          pcall(function() fps = vFmt.getInteger("frame-rate") end)
          pcall(function()
              local f = vFmt.getFloat("frame-rate")
              if f and f > 0 then fps = math.floor(f + 0.5) end
          end)
          if fps <= 0 then fps = 30 end
          if fps > 60 then fps = 60 end

          local bpps = { 0.10, 0.07, 0.045, 0.03 }
          local target = math.floor(w * h * fps * (bpps[quality + 1] or 0.07))
          if primary_file_size > 0 and durationMs and durationMs > 0 then
              local orig = primary_file_size * 8 / (durationMs / 1000)
              if target > orig * 0.85 then target = math.floor(orig * 0.6) end
          end
          if target < 200000 then target = 200000 end
          if target > 20000000 then target = 20000000 end

          local ef = MediaFormat.createVideoFormat("video/avc", w, h)
          ef.setInteger("color-format", 2130708361)
          ef.setInteger("bitrate", target)
          ef.setInteger("frame-rate", fps)
          ef.setInteger("i-frame-interval", 2)
          enc = MediaCodec.createEncoderByType("video/avc")
          enc.configure(ef, nil, nil, 1)
          surface = enc.createInputSurface()
          enc.start()

          dec = MediaCodec.createDecoderByType(vmime)
          dec.configure(vFmt, surface, nil, 0)
          dec.start()

          muxer = MediaMuxer(tmpPath, 0)
          local info = MediaCodec.BufferInfo()
          local einfo = MediaCodec.BufferInfo()
          local inDone, decDone, encDone = false, false, false
          local started, track = false, -1
          local basePts, lastPts = nil, -1
          local wrote = false
          local durUs = (durationMs or 0) * 1000

          while not encDone do
              checkCancel()
              if not inDone then
                  local ii = dec.dequeueInputBuffer(1000)
                  if ii >= 0 then
                      local ib = dec.getInputBuffer(ii)
                      local n = ex.readSampleData(ib, 0)
                      if n < 0 then
                          dec.queueInputBuffer(ii, 0, 0, 0, 4)
                          inDone = true
                      else
                          dec.queueInputBuffer(ii, 0, n, ex.getSampleTime(), 0)
                          ex.advance()
                      end
                  end
              end

              if not decDone then
                  local oi = dec.dequeueOutputBuffer(info, 1000)
                  if oi >= 0 then
                      if info.size > 0 then
                          dec.releaseOutputBuffer(oi, info.presentationTimeUs * 1000)
                          if durUs > 0 and onProgress then onProgress(info.presentationTimeUs * 100 / durUs) end
                      else
                          dec.releaseOutputBuffer(oi, false)
                      end
                      if flagIs(info.flags, 4) then
                          decDone = true
                          enc.signalEndOfInputStream()
                      end
                  end
              end

              while true do
                  local eo = enc.dequeueOutputBuffer(einfo, decDone and 10000 or 1000)
                  if eo == -2 then
                      track = muxer.addTrack(enc.getOutputFormat())
                      muxer.start()
                      started = true
                  elseif eo >= 0 then
                      local ob = enc.getOutputBuffer(eo)
                      local isConfig = flagIs(einfo.flags, 2)
                      if started and (not isConfig) and einfo.size > 0 then
                          local pts = einfo.presentationTimeUs
                          if basePts == nil then
                              basePts = 0
                              if pts > 5000000 then basePts = pts end
                          end
                          local np = pts - basePts
                          if np <= lastPts then np = lastPts + 1 end
                          lastPts = np
                          einfo.presentationTimeUs = np
                          muxer.writeSampleData(track, ob, einfo)
                          wrote = true
                      end
                      enc.releaseOutputBuffer(eo, false)
                      if flagIs(einfo.flags, 4) then
                          encDone = true
                          break
                      end
                  else
                      break
                  end
              end
          end

          dec.stop()
          dec.release()
          dec = nil
          enc.stop()
          enc.release()
          enc = nil
          pcall(function() surface.release() end)
          surface = nil
          if wrote then muxer.stop() end
          muxer.release()
          muxer = nil
          if not wrote then error("The video could not be compressed on this device") end
      end)

      pcall(function() if dec then dec.stop() end end)
      pcall(function() if dec then dec.release() end end)
      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if surface then surface.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() ex.release() end)
      pcall(function() pfd.close() end)
      if not ok then
          pcall(function() File(tmpPath).delete() end)
          error(err, 0)
      end
  end

  local function muxVideoAudio(outPath, vidPath, audSetter, rotation, scale, shiftAfterUs, shiftUs)
      local vex = MediaExtractor()
      local aex = nil
      local muxer = nil
      local ok, err = pcall(function()
          if type(vidPath) == "function" then vidPath(vex) else vex.setDataSource(vidPath) end
          local vIdx, vFmt = -1, nil
          for i = 0, vex.getTrackCount() - 1 do
              local f = vex.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "video/" then
                  vIdx = i
                  vFmt = f
                  break
              end
          end
          if vIdx < 0 then error("Video track missing after compression") end
          vex.selectTrack(vIdx)

          local aFmt = nil
          if audSetter then
              aex = MediaExtractor()
              audSetter(aex)
              for i = 0, aex.getTrackCount() - 1 do
                  local f = aex.getTrackFormat(i)
                  if tostring(f.getString("mime")):sub(1, 6) == "audio/" then
                      aex.selectTrack(i)
                      aFmt = f
                      break
                  end
              end
          end

          muxer = MediaMuxer(outPath, 0)
          if rotation ~= 0 then muxer.setOrientationHint(rotation) end
          local vOut = muxer.addTrack(vFmt)
          local aOut = -1
          if aFmt then aOut = muxer.addTrack(aFmt) end
          muxer.start()

          local buffer = ByteBuffer.allocateDirect(4 * 1024 * 1024)
          local bi = MediaCodec.BufferInfo()
          local vDone = false
          local aDone = (aFmt == nil)
          while not (vDone and aDone) do
              checkCancel()
              local vPts = -1
              if not vDone then
                  vPts = vex.getSampleTime()
                  if vPts < 0 then
                      vDone = true
                  else
                      vPts = math.floor(vPts * (scale or 1))
                      if shiftUs and shiftUs > 0 and vPts >= (shiftAfterUs or 0) then vPts = vPts + shiftUs end
                  end
              end
              local aPts = -1
              if not aDone then
                  aPts = aex.getSampleTime()
                  if aPts < 0 then aDone = true end
              end
              if vDone and aDone then break end

              if not vDone and (aDone or vPts <= aPts) then
                  bi.size = vex.readSampleData(buffer, 0)
                  if bi.size >= 0 then
                      bi.offset = 0
                      bi.presentationTimeUs = vPts
                      bi.flags = vex.getSampleFlags()
                      muxer.writeSampleData(vOut, buffer, bi)
                      vex.advance()
                  else
                      vDone = true
                  end
              elseif not aDone then
                  bi.size = aex.readSampleData(buffer, 0)
                  if bi.size >= 0 then
                      bi.offset = 0
                      bi.presentationTimeUs = aPts
                      bi.flags = aex.getSampleFlags()
                      muxer.writeSampleData(aOut, buffer, bi)
                      aex.advance()
                  else
                      aDone = true
                  end
              end
          end
          muxer.stop()
          muxer.release()
          muxer = nil
      end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() vex.release() end)
      pcall(function() if aex then aex.release() end end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function splitMedia(pfd, wantedUs, makePath)
      local ex = MediaExtractor()
      local parts = {}
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          local formats = {}
          local videoTrack = -1
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              local mime = tostring(f.getString("mime"))
              if mime:sub(1, 6) == "video/" then
                  formats[i] = f
                  ex.selectTrack(i)
                  if videoTrack == -1 then videoTrack = i end
              elseif mime:sub(1, 6) == "audio/" then
                  if not (mime == "audio/mp4a-latm" or mime == "audio/3gpp" or mime == "audio/amr-wb") then
                      error("This audio format (" .. mime .. ") cannot be split without re-encoding. First convert the file to M4A using Compress Audio (High), then split the M4A file.")
                  end
                  formats[i] = f
                  ex.selectTrack(i)
              end
          end
          if next(formats) == nil then error("No audio or video track found in this file") end

          local bounds = {}
          local lastB = 0
          local durUs = (primary_file_duration or 0) * 1000
          local vex, vpfd = nil, nil
          if videoTrack ~= -1 then
              vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
              vex = MediaExtractor()
              vex.setDataSource(vpfd.getFileDescriptor())
              vex.selectTrack(videoTrack)
          end
          for _, w in ipairs(wantedUs) do
              local b = w
              if vex then
                  vex.seekTo(w, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                  local t = vex.getSampleTime()
                  if t >= 0 then b = t end
              end
              if b > lastB and (durUs <= 0 or b < durUs) then
                  bounds[#bounds + 1] = b
                  lastB = b
              end
          end
          pcall(function() if vex then vex.release() end end)
          pcall(function() if vpfd then vpfd.close() end end)
          if #bounds == 0 then error("The split point is too close to the start or the end of the file") end

          local n = #bounds + 1
          for p = 1, n do
              local path = makePath(p)
              local m = newMuxer(path)
              local map = {}
              for tr, f in pairs(formats) do map[tr] = m.addTrack(f) end
              m.start()
              parts[p] = { m = m, map = map, wrote = false, path = path }
          end

          local buffer = ByteBuffer.allocateDirect(4 * 1024 * 1024)
          local bi = MediaCodec.BufferInfo()
          local videoPart, audioPart = 1, 1
          while true do
              bi.size = ex.readSampleData(buffer, 0)
              if bi.size < 0 then break end
              local pts = ex.getSampleTime()
              local tr = ex.getSampleTrackIndex()
              local flags = ex.getSampleFlags()
              local part
              if tr == videoTrack then
                  while videoPart < n and (flags % 2 == 1) and pts >= bounds[videoPart] do
                      videoPart = videoPart + 1
                  end
                  part = videoPart
              else
                  while audioPart < n and pts >= bounds[audioPart] do
                      audioPart = audioPart + 1
                  end
                  part = audioPart
              end
              local shift = 0
              if part > 1 then shift = bounds[part - 1] end
              local np = pts - shift
              if np < 0 then np = 0 end
              local pd = parts[part]
              if pd and pd.map[tr] then
                  bi.offset = 0
                  bi.presentationTimeUs = np
                  bi.flags = flags
                  pd.m.writeSampleData(pd.map[tr], buffer, bi)
                  pd.wrote = true
              end
              ex.advance()
          end
      end)
      pcall(function() ex.release() end)

      local result = {}
      for p = 1, #parts do
          local pd = parts[p]
          if pd.wrote and ok then
              local sok = pcall(function() pd.m.stop() end)
              pcall(function() pd.m.release() end)
              if sok then result[#result + 1] = pd.path else pcall(function() File(pd.path).delete() end) end
          else
              pcall(function() pd.m.release() end)
              pcall(function() File(pd.path).delete() end)
          end
      end
      if not ok then error(err, 0) end
      if #result == 0 then error("Nothing could be written. Try another split time.") end
      return result
  end

  -- MediaCodec's configure() overload contains nullable Surface and MediaCrypto
  -- parameters. Some Lua/Java bridges try to inspect nil arguments and crash
  -- with Object.getClass() on a null reference. Invoke that exact overload
  -- through reflection, leaving the two nullable slots as Java nulls.
  local function configureCodecWithoutSurface(codec, format, flags)
      local methods = codec.getClass().getMethods()
      for i = 0, methods.length - 1 do
          local method = methods[i]
          if tostring(method.getName()) == "configure" then
              local params = method.getParameterTypes()
              if params ~= nil and params.length == 4
                  and tostring(params[1].getName()) == "android.view.Surface"
                  and tostring(params[2].getName()) == "android.media.MediaCrypto" then
                  local ReflectArray = luajava.bindClass("java.lang.reflect.Array")
                  local ObjectClass = luajava.bindClass("java.lang.Class").forName("java.lang.Object")
                  local args = ReflectArray.newInstance(ObjectClass, 4)
                  args[0] = format
                  args[3] = luajava.bindClass("java.lang.Integer").valueOf(flags)
                  method.invoke(codec, args)
                  return true
              end
          end
      end
      error("Could not find the MediaCodec.configure(MediaFormat, Surface, MediaCrypto, int) method")
  end

  local function decodeAudioToPcm(pfd, pcmPath, onProgress, durationMs, allowMissing)
      local ex = MediaExtractor()
      local codec, outs, fch = nil, nil, nil
      local rate, ch = nil, nil
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          local idx, fmt = -1, nil
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "audio/" then
                  idx = i
                  fmt = f
                  break
              end
          end
          if idx < 0 then
              if allowMissing then return end
              error("No audio track found in this file")
          end
          ex.selectTrack(idx)
          local mime = tostring(fmt.getString("mime"))
          rate = fmt.getInteger("sample-rate")
          ch = fmt.getInteger("channel-count")
          local durUs = (durationMs or 0) * 1000

          outs = FileOutputStream(pcmPath)
          fch = outs.getChannel()
          local info = MediaCodec.BufferInfo()

          if mime == "audio/raw" then
              local buf = ByteBuffer.allocateDirect(262144)
              while true do
                  checkCancel()
                  buf.clear()
                  local n = ex.readSampleData(buf, 0)
                  if n < 0 then break end
                  buf.position(0)
                  buf.limit(n)
                  fch.write(buf)
                  local t = ex.getSampleTime()
                  ex.advance()
                  if durUs > 0 and t > 0 and onProgress then onProgress(t * 100 / durUs) end
              end
          else
              codec = MediaCodec.createDecoderByType(mime)
              codec.configure(fmt, nil, nil, 0)
              codec.start()
              local inDone, outDone = false, false
              while not outDone do
                  checkCancel()
                  if not inDone then
                      local ii = codec.dequeueInputBuffer(1000)
                      if ii >= 0 then
                          local ib = codec.getInputBuffer(ii)
                          if ib == nil then
                              codec.queueInputBuffer(ii, 0, 0, 0, 0)       -- no buffer yet: give it back and try again
                          else
                              local n = ex.readSampleData(ib, 0)
                              if n < 0 then
                                  codec.queueInputBuffer(ii, 0, 0, 0, 4)
                                  inDone = true
                              else
                                  codec.queueInputBuffer(ii, 0, n, ex.getSampleTime(), 0)
                                  ex.advance()
                              end
                          end
                      end
                  end
                  local oi = codec.dequeueOutputBuffer(info, 1000)
                  if oi >= 0 then
                      local ob = codec.getOutputBuffer(oi)
                      if info.size > 0 then fch.write(ob) end
                      codec.releaseOutputBuffer(oi, false)
                      if flagIs(info.flags, 4) then outDone = true end
                      if durUs > 0 and onProgress then onProgress(info.presentationTimeUs * 100 / durUs) end
                  elseif oi == -2 then
                      local nf = codec.getOutputFormat()
                      rate = nf.getInteger("sample-rate")
                      ch = nf.getInteger("channel-count")
                  end
              end
              codec.stop()
              codec.release()
              codec = nil
          end
          fch.close()
          outs.close()
          fch = nil
          outs = nil
          if ch > 2 then error("More than 2 audio channels is not supported") end
          if File(pcmPath).length() <= 0 then error("No audio could be decoded from this file") end
      end)
      pcall(function() if codec then codec.stop() end end)
      pcall(function() if codec then codec.release() end end)
      pcall(function() ex.release() end)
      pcall(function() if fch then fch.close() end end)
      pcall(function() if outs then outs.close() end end)
      pcall(function() pfd.close() end)
      if not ok then error(err, 0) end
      return rate, ch
  end

  local function encodePcmToM4a(pcmPath, outPath, rate, ch, bitrate, onProgress)
      if rate > 48000 then error("Sample rate above 48000 Hz is not supported") end
      local enc, muxer, ins = nil, nil, nil
      local ok, err = pcall(function()
          local pcmSize = File(pcmPath).length()
          if pcmSize <= 0 then error("There is no audio to save") end
          local br = bitrate
          if ch == 1 then br = math.floor(bitrate / 2) end
          local ef = MediaFormat.createAudioFormat("audio/mp4a-latm", rate, ch)
          ef.setInteger("aac-profile", 2)
          ef.setInteger("bitrate", br)
          ef.setInteger("max-input-size", 65536)
          enc = MediaCodec.createEncoderByType("audio/mp4a-latm")
          enc.configure(ef, nil, nil, 1)
          enc.start()

          muxer = MediaMuxer(outPath, 0)
          ins = FileInputStream(pcmPath)
          local ich = ins.getChannel()
          local info = MediaCodec.BufferInfo()
          local totalBytes = 0
          local started, aTrack = false, -1
          local inDone, outDone = false, false
          while not outDone do
              checkCancel()
              if not inDone then
                  local ii = enc.dequeueInputBuffer(1000)
                  if ii >= 0 then
                      local ib = enc.getInputBuffer(ii)
                      ib.clear()
                      local n = ich.read(ib)
                      if n < 0 then
                          enc.queueInputBuffer(ii, 0, 0, 0, 4)
                          inDone = true
                      else
                          local pts = math.floor(totalBytes / (2 * ch) * 1000000 / rate)
                          enc.queueInputBuffer(ii, 0, n, pts, 0)
                          totalBytes = totalBytes + n
                      end
                  end
              end
              local oi = enc.dequeueOutputBuffer(info, 1000)
              if oi == -2 then
                  aTrack = muxer.addTrack(enc.getOutputFormat())
                  muxer.start()
                  started = true
              elseif oi >= 0 then
                  local ob = enc.getOutputBuffer(oi)
                  local isConfig = flagIs(info.flags, 2)
                  if started and (not isConfig) and info.size > 0 then
                      muxer.writeSampleData(aTrack, ob, info)
                  end
                  enc.releaseOutputBuffer(oi, false)
                  if flagIs(info.flags, 4) then outDone = true end
                  if onProgress then onProgress(totalBytes * 100 / pcmSize) end
              end
          end
          enc.stop()
          enc.release()
          enc = nil
          if started then muxer.stop() end
          muxer.release()
          muxer = nil
          ins.close()
          ins = nil
      end)
      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() if ins then ins.close() end end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function writeSilentPcm(path, frames, ch)
      local f = assert(io.open(path, "wb"))
      local bytes = math.floor(frames) * ch * 2
      local chunk = string.rep("\0", 65536)
      while bytes > 0 do
          local take = math.min(bytes, 65536)
          if take == 65536 then f:write(chunk) else f:write(string.rep("\0", take)) end
          bytes = bytes - take
      end
      f:close()
  end

  local function fxMixPcm(mainPcm, rate, ch, fxPcm, rate2, ch2, outPcm, startFrame, lenFrames, vol, pause, loop, onProgress)
      local floor = math.floor
      local mf = assert(io.open(mainPcm, "rb"))
      local bf = assert(io.open(fxPcm, "rb"))
      local of = assert(io.open(outPcm, "wb"))
      local written = 0
      local ok, err = pcall(function()
          local fb = 2 * ch
          local mainFrames = floor(mf:seek("end") / fb)
          mf:seek("set", 0)
          local fxFrames = floor(bf:seek("end") / (2 * ch2))
          if fxFrames <= 0 then error("The effect file has no sound") end
          if mainFrames <= 0 then error("The main file has no sound") end
          if startFrame > mainFrames then startFrame = mainFrames end

          local remaining = startFrame
          while remaining > 0 do
              checkCancel()
              local take = math.min(remaining, 32768)
              local d = mf:read(take * fb)
              if not d then break end
              local got = floor(#d / fb)
              if got <= 0 then break end
              of:write(d)
              remaining = remaining - got
          end

          local ratio = rate2 / rate
          local function readFx(startF, nF)
              local t = {}
              local filled = 0
              local pos = startF
              while filled < nF do
                  if pos >= fxFrames then
                      if loop then pos = pos % fxFrames else break end
                  end
                  local take = math.min(nF - filled, fxFrames - pos)
                  bf:seek("set", pos * ch2 * 2)
                  local data = bf:read(take * ch2 * 2)
                  if not data then break end
                  local got = floor(#data / (2 * ch2))
                  if got <= 0 then break end
                  local vals = { string.unpack("<" .. string.rep("h", got * ch2), data) }
                  local base = filled * ch2
                  for k = 1, got * ch2 do t[base + k] = vals[k] end
                  filled = filled + got
                  pos = pos + got
              end
              return t
          end

          local N = 1024
          while written < lenFrames do
              checkCancel()
              local n = math.min(N, lenFrames - written)
              local mt = nil
              if not pause then
                  local d = mf:read(n * fb)
                  if not d then break end
                  n = floor(#d / fb)
                  if n <= 0 then break end
                  mt = { string.unpack("<" .. string.rep("h", n * ch), d) }
              end
              local bs = floor(written * ratio)
              local be = floor((written + n) * ratio)
              local bt = readFx(bs, be - bs + 1)
              local out = {}
              for i = 0, n - 1 do
                  local rel = floor((written + i) * ratio) - bs
                  for c = 0, ch - 1 do
                      local sv
                      if ch == 1 and ch2 >= 2 then
                          sv = ((bt[rel * ch2 + 1] or 0) + (bt[rel * ch2 + 2] or 0)) / 2
                      else
                          local sc = (c < ch2) and c or 0
                          sv = bt[rel * ch2 + sc + 1] or 0
                      end
                      local v = sv * vol
                      if mt then v = v + mt[i * ch + c + 1] end
                      if v > 28000 then
                          local dd = v - 28000
                          v = 28000 + 4767 * dd / (4767 + dd)
                      elseif v < -28000 then
                          local dd = -v - 28000
                          v = -(28000 + 4767 * dd / (4767 + dd))
                      end
                      if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                      out[i * ch + c + 1] = floor(v)
                  end
              end
              local cnt = n * ch
              of:write(string.pack("<" .. string.rep("h", cnt), table.unpack(out, 1, cnt)))
              written = written + n
              if onProgress then onProgress(written * 100 / lenFrames) end
          end

          while true do
              checkCancel()
              local d = mf:read(262144)
              if not d then break end
              of:write(d)
          end
      end)
      pcall(function() mf:close() end)
      pcall(function() bf:close() end)
      pcall(function() of:close() end)
      if not ok then error(err, 0) end
      return written
  end

  -- Adds the audio of srcPath to destPath, converted to the wanted sample rate and channel count
  -- (linear interpolation). maxOutFrames (optional) limits how much is added. Returns the frames added.
  local function appendPcm(destPath, srcPath, rate2, ch2, rate, ch, maxOutFrames)
      local floor = math.floor
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local dest = assert(io.open(destPath, "ab"))
      local src = assert(io.open(srcPath, "rb"))
      local written = 0
      local ok, err = pcall(function()
          local srcFrames = floor(src:seek("end") / (2 * ch2))
          local outFrames = floor(srcFrames * rate / rate2)
          if maxOutFrames ~= nil and maxOutFrames < outFrames then outFrames = maxOutFrames end
          if rate2 == rate and ch2 == ch then
              src:seek("set", 0)
              local bytesLeft = outFrames * 2 * ch
              while bytesLeft > 0 do
                  checkCancel()
                  local d = src:read(math.min(262144, bytesLeft))
                  if not d or #d == 0 then break end
                  dest:write(d)
                  bytesLeft = bytesLeft - #d
                  written = written + floor(#d / (2 * ch))
              end
              return
          end
          local ratio = rate2 / rate
          local out = {}
          local i = 0
          while i < outFrames do
              checkCancel()
              local n = math.min(2048, outFrames - i)
              local s0 = floor(i * ratio)
              local s1 = floor((i + n - 1) * ratio) + 1
              if s1 > srcFrames - 1 then s1 = srcFrames - 1 end
              src:seek("set", s0 * ch2 * 2)
              local data = src:read((s1 - s0 + 1) * ch2 * 2)
              if not data then break end
              local got = floor(#data / (2 * ch2))
              if got <= 0 then break end
              local vals = { sunpack("<" .. srep("h", got * ch2), data) }
              local last = got - 1
              for k = 0, n - 1 do
                  local pos = (i + k) * ratio
                  local i0 = floor(pos)
                  local fr = pos - i0
                  local rel = i0 - s0
                  if rel > last then rel = last end
                  local rel2 = rel + 1
                  if rel2 > last then rel2 = rel end
                  if ch2 == ch then
                      for c = 1, ch do
                          local a, b = vals[rel * ch + c], vals[rel2 * ch + c]
                          out[k * ch + c] = (a + (b - a) * fr + 0.5) // 1
                      end
                  elseif ch2 == 1 then
                      local a, b = vals[rel + 1], vals[rel2 + 1]
                      local v = (a + (b - a) * fr + 0.5) // 1
                      for c = 1, ch do out[k * ch + c] = v end
                  else
                      -- more channels to fewer: average them
                      local a, b = 0, 0
                      for c = 1, ch2 do a = a + vals[rel * ch2 + c]; b = b + vals[rel2 * ch2 + c] end
                      a, b = a / ch2, b / ch2
                      local v = (a + (b - a) * fr + 0.5) // 1
                      for c = 1, ch do out[k * ch + c] = v end
                  end
              end
              local cnt = n * ch
              dest:write(spack("<" .. srep("h", cnt), tunpack(out, 1, cnt)))
              i = i + n
              written = written + n
          end
      end)
      pcall(function() dest:close() end)
      pcall(function() src:close() end)
      if not ok then error(err, 0) end
      return written
  end

  local function appendSilence(destPath, frames, ch)
      local dest = assert(io.open(destPath, "ab"))
      local ok, err = pcall(function()
          local left = frames * ch * 2
          while left > 0 do
              local n = math.min(65536, left)
              dest:write(string.rep("\0", n))
              left = left - n
          end
      end)
      pcall(function() dest:close() end)
      if not ok then error(err, 0) end
  end

  -- Merge Audio: every file can have its own format (MP3, M4A, AAC, WAV, OGG, FLAC, AMR, the sound of a
  -- video ...). Each one is decoded, brought to one common sample rate and channel count, joined and saved.
  local function mergeAudioFiles(uris, outPath, onProgress, stamp)
      local pcmAll = tmpFile("mrg_" .. stamp .. ".pcm")
      local temps = { pcmAll }
      local ok, err = pcall(function()
          local n = #uris
          local items = {}
          for idx, uri in ipairs(uris) do
              checkCancel()
              local fd = ctx.getContentResolver().openFileDescriptor(uri, "r")
              local pcm = tmpFile("mrgp_" .. stamp .. "_" .. idx .. ".pcm")
              temps[#temps + 1] = pcm
              local dur = getMediaDuration(uri)
              local okd, r, c = pcall(decodeAudioToPcm, fd, pcm, function(p)
                  if onProgress then onProgress(((idx - 1) + p / 100) / n * 70) end
              end, dur, false)
              if not okd then
                  if tostring(r):find("Cancelled", 1, true) then error(r, 0) end
                  error("File " .. idx .. ": " .. tostring(r), 0)
              end
              items[idx] = { pcm = pcm, rate = r, ch = c }
          end
          -- the joined file uses the best of all files (highest rate, most channels)
          -- Use a broadly supported AAC input format for every TTS engine.
          -- Third-party engines can emit unusual WAV sample rates/channel layouts;
          -- passing those directly to MediaCodec causes configure() failures on some devices.
          local rate, ch = 44100, 1
          File(pcmAll).delete()
          for idx, it in ipairs(items) do
              checkCancel()
              appendPcm(pcmAll, it.pcm, it.rate, it.ch, rate, ch)
              File(it.pcm).delete()
              if onProgress then onProgress(70 + idx / n * 15) end
          end
          encodePcmToM4a(pcmAll, outPath, rate, ch, 192000, function(p)
              if onProgress then onProgress(85 + p * 0.14) end
          end)
      end)
      for _, t in ipairs(temps) do
          pcall(function() File(t).delete() end)
      end
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function mergeVideoFiles(uris, outPath, onProgress)
      local muxer = nil
      local ok, err = pcall(function()
          local pfd0 = ctx.getContentResolver().openFileDescriptor(uris[1], "r")
          local ex0 = MediaExtractor()
          ex0.setDataSource(pfd0.getFileDescriptor())
          local vFmt, aFmt, vMime, aMime, vw, vh = nil, nil, nil, nil, 0, 0
          for i = 0, ex0.getTrackCount() - 1 do
              local f = ex0.getTrackFormat(i)
              local m = tostring(f.getString("mime"))
              if m:sub(1, 6) == "video/" and not vFmt then
                  vFmt = f
                  vMime = m
                  vw = f.getInteger("width")
                  vh = f.getInteger("height")
              elseif m:sub(1, 6) == "audio/" and not aFmt then
                  aFmt = f
                  aMime = m
              end
          end
          ex0.release()
          pfd0.close()
          if not vFmt then error("The first file has no video") end

          muxer = newMuxer(outPath)
          local vOut = muxer.addTrack(vFmt)
          local aOut = -1
          if aFmt then aOut = muxer.addTrack(aFmt) end
          muxer.start()

          local defAudioDur = 23220
          pcall(function()
              defAudioDur = math.floor(1024 * 1000000 / aFmt.getInteger("sample-rate"))
          end)

          local buffer = ByteBuffer.allocateDirect(4 * 1024 * 1024)
          local bi = MediaCodec.BufferInfo()
          local offset = 0
          for k, uri in ipairs(uris) do
              checkCancel()
              local pfd = ctx.getContentResolver().openFileDescriptor(uri, "r")
              local ex = MediaExtractor()
              ex.setDataSource(pfd.getFileDescriptor())
              local map, durDef = {}, {}
              local gotV, gotA = false, false
              for i = 0, ex.getTrackCount() - 1 do
                  local f = ex.getTrackFormat(i)
                  local m = tostring(f.getString("mime"))
                  if m:sub(1, 6) == "video/" and not gotV then
                      if m ~= vMime or f.getInteger("width") ~= vw or f.getInteger("height") ~= vh then
                          error("File " .. k .. " has a different video format or size. Videos must match to be joined without re-encoding. First make them the same size, for example with Aspect Ratio.")
                      end
                      map[i] = vOut
                      durDef[i] = 33333
                      ex.selectTrack(i)
                      gotV = true
                  elseif m:sub(1, 6) == "audio/" and aFmt and not gotA then
                      if m == aMime then
                          map[i] = aOut
                          durDef[i] = defAudioDur
                          ex.selectTrack(i)
                          gotA = true
                      end
                  end
              end
              if not gotV then error("File " .. k .. " has no video") end

              local startPts = ex.getSampleTime()
              if startPts < 0 then startPts = 0 end
              local lastPts, lastDur = {}, {}
              local maxEnd = 0
              while true do
                  bi.size = ex.readSampleData(buffer, 0)
                  if bi.size < 0 then break end
                  local pts = ex.getSampleTime()
                  local tr = ex.getSampleTrackIndex()
                  local out = map[tr]
                  if out then
                      local rel = pts - startPts
                      if rel < 0 then rel = 0 end
                      bi.offset = 0
                      bi.presentationTimeUs = rel + offset
                      bi.flags = ex.getSampleFlags()
                      muxer.writeSampleData(out, buffer, bi)
                      local prev = lastPts[tr]
                      if prev and rel > prev then lastDur[tr] = rel - prev end
                      if (not prev) or rel > prev then lastPts[tr] = rel end
                      local e = lastPts[tr] + (lastDur[tr] or durDef[tr])
                      if e > maxEnd then maxEnd = e end
                  end
                  ex.advance()
              end
              ex.release()
              pfd.close()
              offset = offset + maxEnd
              if onProgress then onProgress(k * 99 / #uris) end
          end
          muxer.stop()
          muxer.release()
          muxer = nil
      end)
      pcall(function() if muxer then muxer.release() end end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  -- ===== Merge Video =====
  -- Reads what a video file contains (codec, size, rotation, sound) without playing it.
  local function probeMedia(uri)
      local JArray = luajava.bindClass("java.lang.reflect.Array")
      local byteT = luajava.bindClass("java.lang.Byte").TYPE
      local info = { hasVideo = false, hasAudio = false, rot = 0, fps = 0, durUs = 0, csd0 = "", csd1 = "" }
      local pfd = ctx.getContentResolver().openFileDescriptor(uri, "r")
      local ex = MediaExtractor()
      local function csdKey(f, key)
          local s = ""
          pcall(function()
              local bb = f.getByteBuffer(key)
              if bb ~= nil then
                  local n = bb.remaining()
                  local arr = JArray.newInstance(byteT, n)
                  bb.duplicate().get(arr)
                  local t = {}
                  for i = 0, n - 1 do t[#t + 1] = string.format("%02x", JArray.getByte(arr, i) & 0xFF) end
                  s = table.concat(t)
              end
          end)
          return s
      end
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              local m = tostring(f.getString("mime"))
              if m:sub(1, 6) == "video/" and not info.hasVideo then
                  info.hasVideo = true
                  info.vmime = m
                  info.w = f.getInteger("width")
                  info.h = f.getInteger("height")
                  pcall(function() info.rot = f.getInteger("rotation-degrees") end)
                  pcall(function() info.fps = f.getInteger("frame-rate") end)
                  pcall(function()
                      local fl = f.getFloat("frame-rate")
                      if fl and fl > 0 then info.fps = math.floor(fl + 0.5) end
                  end)
                  pcall(function() info.durUs = f.getLong("durationUs") end)
                  info.csd0 = csdKey(f, "csd-0")
                  info.csd1 = csdKey(f, "csd-1")
              elseif m:sub(1, 6) == "audio/" and not info.hasAudio then
                  info.hasAudio = true
                  info.amime = m
                  info.arate = f.getInteger("sample-rate")
                  info.ach = f.getInteger("channel-count")
              end
          end
      end)
      pcall(function() ex.release() end)
      pcall(function() pfd.close() end)
      if not ok then error(err, 0) end
      return info
  end

  -- true when the clips can be joined as they are (same codec, size, rotation and sound format)
  local function canRemuxVideos(probes)
      local a = probes[1]
      for k = 2, #probes do
          local b = probes[k]
          if b.vmime ~= a.vmime or b.w ~= a.w or b.h ~= a.h or b.rot ~= a.rot then return false end
          if b.csd0 ~= a.csd0 or b.csd1 ~= a.csd1 then return false end
          if b.hasAudio ~= a.hasAudio then return false end
          if a.hasAudio and (b.amime ~= a.amime or b.arate ~= a.arate or b.ach ~= a.ach) then return false end
      end
      return true
  end

  -- puts the video track of vPath and the audio track of aPath (optional) into one MP4 file
  local function muxPictureAndSoundFiles(vPath, aPath, outPath)
      local exV, exA, muxer = MediaExtractor(), nil, nil
      local ok, err = pcall(function()
          exV.setDataSource(vPath)
          local vf = nil
          for i = 0, exV.getTrackCount() - 1 do
              local f = exV.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "video/" then
                  exV.selectTrack(i)
                  vf = f
                  break
              end
          end
          if not vf then error("The converted video has no picture") end
          local af = nil
          if aPath then
              exA = MediaExtractor()
              if type(aPath) == "function" then aPath(exA) else exA.setDataSource(aPath) end
              for i = 0, exA.getTrackCount() - 1 do
                  local f = exA.getTrackFormat(i)
                  if tostring(f.getString("mime")):sub(1, 6) == "audio/" then
                      exA.selectTrack(i)
                      af = f
                      break
                  end
              end
          end
          muxer = MediaMuxer(outPath, 0)
          local vOut = muxer.addTrack(vf)
          local aOut = -1
          if af then aOut = muxer.addTrack(af) end
          muxer.start()
          local buf = ByteBuffer.allocateDirect(8 * 1024 * 1024)
          local bi = MediaCodec.BufferInfo()
          while true do
              checkCancel()
              local tV = exV.getSampleTime()
              local tA = -1
              if af then tA = exA.getSampleTime() end
              if tV < 0 and tA < 0 then break end
              local useV = (tV >= 0) and (tA < 0 or tV <= tA)
              local ex = useV and exV or exA
              if ex == nil then error("internal error: the " .. (useV and "picture" or "sound") .. " reader is missing") end
              local track = useV and vOut or aOut
              buf.clear()
              local n = ex.readSampleData(buf, 0)
              if n < 0 then
                  if useV then tV = -1 else tA = -1 end
                  ex.advance()
              else
                  bi.offset = 0
                  bi.size = n
                  bi.presentationTimeUs = ex.getSampleTime()
                  bi.flags = ex.getSampleFlags()
                  muxer.writeSampleData(track, buf, bi)
                  ex.advance()
              end
          end
          muxer.stop()
          muxer.release()
          muxer = nil
      end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() exV.release() end)
      pcall(function() if exA then exA.release() end end)
      if not ok then error(err, 0) end
  end

  -- Moves the MP4 index (moov) to the front of the file ("fast start"), so the video starts playing at once
  -- when it is shared, streamed or uploaded (WhatsApp, Facebook, YouTube ...). Nothing is converted.
  -- If anything looks wrong the original file is left untouched.
  local function makeFastStart(path)
      local unpack, pack, tconcat, srep = string.unpack, string.pack, table.concat, string.rep
      local tmpPath = path .. ".fs"
      local fin = io.open(path, "rb")
      if not fin then return false end
      local fout = nil
      local ok, res = pcall(function()
          local size = fin:seek("end")
          local atoms = {}
          local pos = 0
          while pos + 8 <= size do
              fin:seek("set", pos)
              local h = fin:read(16)
              if not h or #h < 8 then error("bad file") end
              local sz, typ = unpack(">I4c4", h)
              if sz == 1 then
                  if #h < 16 then error("bad file") end
                  sz = unpack(">I8", h, 9)
              elseif sz == 0 then
                  sz = size - pos
              end
              if sz < 8 or pos + sz > size then error("bad atom") end
              atoms[#atoms + 1] = { type = typ, pos = pos, size = sz }
              pos = pos + sz
          end
          local moovI, mdatI
          for i, a in ipairs(atoms) do
              if a.type == "moov" and not moovI then moovI = i end
              if a.type == "mdat" and not mdatI then mdatI = i end
          end
          if not moovI or not mdatI then return false end
          if atoms[moovI].pos < atoms[mdatI].pos then return false end      -- already fast start
          local moov = atoms[moovI]
          if moov.size > 64 * 1024 * 1024 then return false end
          fin:seek("set", moov.pos)
          local data = fin:read(moov.size)
          if not data or #data ~= moov.size then error("bad moov") end
          local delta = moov.size

          -- add `delta` to every chunk offset of every track
          local pieces, last = {}, 1
          local function patchTable(first, cnt, width)
              pieces[#pieces + 1] = data:sub(last, first - 1)
              local fmt1 = (width == 4) and "I4" or "I8"
              local i = 0
              while i < cnt do
                  local n = math.min(1000, cnt - i)
                  local vals = { unpack(">" .. srep(fmt1, n), data, first + i * width) }
                  for k = 1, n do
                      vals[k] = vals[k] + delta
                      if width == 4 and vals[k] > 0xFFFFFFFF then error("file too big for fast start") end
                  end
                  pieces[#pieces + 1] = pack(">" .. srep(fmt1, n), table.unpack(vals, 1, n))
                  i = i + n
              end
              last = first + cnt * width
          end
          local function walk(s, e)
              local p = s
              while p + 7 <= e do
                  local bsz, btype = unpack(">I4c4", data, p)
                  local h = 8
                  if bsz == 1 then bsz = unpack(">I8", data, p + 8); h = 16 end
                  if bsz < 8 or p + bsz - 1 > e then error("bad box") end
                  local be = p + bsz - 1
                  if btype == "trak" or btype == "mdia" or btype == "minf" or btype == "stbl" then
                      walk(p + h, be)
                  elseif btype == "stco" then
                      local cnt = unpack(">I4", data, p + h + 4)
                      patchTable(p + h + 8, cnt, 4)
                  elseif btype == "co64" then
                      local cnt = unpack(">I4", data, p + h + 4)
                      patchTable(p + h + 8, cnt, 8)
                  end
                  p = p + bsz
              end
          end
          local mh = 8
          if unpack(">I4", data, 1) == 1 then mh = 16 end
          walk(1 + mh, #data)
          pieces[#pieces + 1] = data:sub(last)
          local newMoov = tconcat(pieces)
          if #newMoov ~= #data then error("moov size changed") end

          fout = assert(io.open(tmpPath, "wb"))
          pcall(function() fout:setvbuf("full", 262144) end)
          local function copyRange(from, len)
              fin:seek("set", from)
              local left = len
              while left > 0 do
                  local d = fin:read(math.min(1048576, left))
                  if not d or #d == 0 then error("read failed") end
                  fout:write(d)
                  left = left - #d
              end
          end
          local written = 0
          -- everything in front of the media data (ftyp ...), then the index, then the rest
          for i, a in ipairs(atoms) do
              if i < mdatI and i ~= moovI then copyRange(a.pos, a.size); written = written + a.size end
          end
          fout:write(newMoov)
          written = written + #newMoov
          for i, a in ipairs(atoms) do
              if i >= mdatI and i ~= moovI then copyRange(a.pos, a.size); written = written + a.size end
          end
          fout:close()
          fout = nil
          if written ~= size then error("size mismatch") end
          return true
      end)
      pcall(function() fin:close() end)
      pcall(function() if fout then fout:close() end end)
      if ok and res == true then
          -- put the finished file in place of the original; the video is never lost
          local okR = false
          pcall(function() okR = File(tmpPath).renameTo(File(path)) end)
          if not okR then
              pcall(function()
                  local fi = assert(io.open(tmpPath, "rb"))
                  local fo2 = assert(io.open(path, "wb"))
                  while true do
                      local d = fi:read(1048576)
                      if not d then break end
                      fo2:write(d)
                  end
                  fi:close()
                  fo2:close()
                  File(tmpPath).delete()
                  okR = true
              end)
          end
          return okR
      end
      pcall(function() File(tmpPath).delete() end)
      return false
  end

  -- Clips with different codec, size, rotation or sound format: every clip is decoded, drawn onto one common
  -- picture size (the size of the first clip, black bars if the shape differs) and encoded again as H.264.
  -- The sounds are brought to one format, each cut or padded to the length of its picture, and joined.
  local function mergeVideoTranscode(uris, probes, outPath, onProgress, stamp)
      local JArray = luajava.bindClass("java.lang.reflect.Array")
      local IntT = luajava.bindClass("java.lang.Integer").TYPE
      local FloatT = luajava.bindClass("java.lang.Float").TYPE
      local ClassC = luajava.bindClass("java.lang.Class")
      local EGL14 = luajava.bindClass("android.opengl.EGL14")
      local EGLExt = luajava.bindClass("android.opengl.EGLExt")
      local GLES20 = luajava.bindClass("android.opengl.GLES20")
      local GLES11Ext = luajava.bindClass("android.opengl.GLES11Ext")
      local STexture = luajava.bindClass("android.graphics.SurfaceTexture")
      local SurfaceC = luajava.bindClass("android.view.Surface")
      local OES = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
      local floor = math.floor

      local function mkIntArr(list)
          local a = JArray.newInstance(IntT, #list)
          for i, v in ipairs(list) do JArray.setInt(a, i - 1, v) end
          return a
      end
      local function mkFloatBuf(list)
          local bb = ByteBuffer.allocateDirect(#list * 4)
          bb.order(ByteOrder.nativeOrder())
          local fbuf = bb.asFloatBuffer()
          for _, v in ipairs(list) do fbuf.put(v) end
          fbuf.position(0)
          return fbuf
      end
      local function compile(kind, src)
          local sh = GLES20.glCreateShader(kind)
          GLES20.glShaderSource(sh, src)
          GLES20.glCompileShader(sh)
          local st = mkIntArr({ 0 })
          GLES20.glGetShaderiv(sh, GLES20.GL_COMPILE_STATUS, st, 0)
          if JArray.getInt(st, 0) == 0 then
              error("Shader compile failed: " .. tostring(GLES20.glGetShaderInfoLog(sh)))
          end
          return sh
      end

      local vidTmp = tmpFile("mgv_" .. stamp .. ".mp4")
      local audTmp = tmpFile("mga_" .. stamp .. ".m4a")
      local pcmAll = tmpFile("mgva_" .. stamp .. ".pcm")
      local temps = { vidTmp, audTmp, pcmAll }
      local dec, enc, muxer, encSurface, stex, decSurface = nil, nil, nil, nil, nil, nil
      local dpy, eglCtx, eglSurf = nil, nil, nil
      local clipDurs = {}

      local ok, err = pcall(function()
          local totalUs = 0
          for _, p in ipairs(probes) do totalUs = totalUs + (p.durUs or 0) end
          if totalUs <= 0 then totalUs = 1000000 * #uris * 10 end

          -- common picture size and speed: from the first clip, at most 1920 on the long side
          local p1 = probes[1]
          local dw1, dh1 = p1.w, p1.h
          if p1.rot == 90 or p1.rot == 270 then dw1, dh1 = p1.h, p1.w end
          local long = math.max(dw1, dh1)
          local k0 = 1
          if long > 1920 then k0 = 1920 / long end
          local tw = floor(dw1 * k0 / 2 + 0.5) * 2
          local th = floor(dh1 * k0 / 2 + 0.5) * 2
          if tw < 16 then tw = 16 end
          if th < 16 then th = 16 end
          local fps = p1.fps or 30
          if fps <= 0 then fps = 30 end
          if fps > 60 then fps = 60 end
          if fps < 15 then fps = 15 end
          local target = floor(tw * th * fps * 0.09)
          if target < 800000 then target = 800000 end
          if target > 16000000 then target = 16000000 end

          local ef = MediaFormat.createVideoFormat("video/avc", tw, th)
          ef.setInteger("color-format", 2130708361)
          ef.setInteger("bitrate", target)
          ef.setInteger("frame-rate", fps)
          ef.setInteger("i-frame-interval", 2)
          enc = MediaCodec.createEncoderByType("video/avc")
          enc.configure(ef, nil, nil, 1)
          encSurface = enc.createInputSurface()
          enc.start()

          dpy = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
          local ver = mkIntArr({ 0, 0 })
          if not EGL14.eglInitialize(dpy, ver, 0, ver, 1) then error("EGL could not start") end
          local cfgAttr = mkIntArr({
              EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
              EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
              EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE })
          local cfgs = JArray.newInstance(ClassC.forName("android.opengl.EGLConfig"), 1)
          local num = mkIntArr({ 0 })
          if not EGL14.eglChooseConfig(dpy, cfgAttr, 0, cfgs, 0, 1, num, 0) then error("EGL config was not found") end
          local cfg = JArray.get(cfgs, 0)
          eglCtx = EGL14.eglCreateContext(dpy, cfg, EGL14.EGL_NO_CONTEXT,
              mkIntArr({ EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE }), 0)
          eglSurf = EGL14.eglCreateWindowSurface(dpy, cfg, encSurface, mkIntArr({ EGL14.EGL_NONE }), 0)
          if not EGL14.eglMakeCurrent(dpy, eglSurf, eglSurf, eglCtx) then error("EGL could not be made current") end

          local vs = compile(GLES20.GL_VERTEX_SHADER,
              "attribute vec2 aPosition;\nattribute vec2 aTexCoord;\nuniform mat4 uSTMatrix;\nvarying vec2 vTexCoord;\nvoid main() {\n  gl_Position = vec4(aPosition, 0.0, 1.0);\n  vTexCoord = (uSTMatrix * vec4(aTexCoord, 0.0, 1.0)).xy;\n}\n")
          local fs = compile(GLES20.GL_FRAGMENT_SHADER,
              "#extension GL_OES_EGL_image_external : require\nprecision mediump float;\nvarying vec2 vTexCoord;\nuniform samplerExternalOES sTexture;\nvoid main() {\n  gl_FragColor = texture2D(sTexture, vTexCoord);\n}\n")
          local prog = GLES20.glCreateProgram()
          GLES20.glAttachShader(prog, vs)
          GLES20.glAttachShader(prog, fs)
          GLES20.glLinkProgram(prog)
          local lst = mkIntArr({ 0 })
          GLES20.glGetProgramiv(prog, GLES20.GL_LINK_STATUS, lst, 0)
          if JArray.getInt(lst, 0) == 0 then error("The GL program could not be linked") end
          local posLoc = GLES20.glGetAttribLocation(prog, "aPosition")
          local tcLoc = GLES20.glGetAttribLocation(prog, "aTexCoord")
          local stLoc = GLES20.glGetUniformLocation(prog, "uSTMatrix")
          local tcBuf = mkFloatBuf({ 0, 0, 1, 0, 0, 1, 1, 1 })

          local texArr = mkIntArr({ 0 })
          GLES20.glGenTextures(1, texArr, 0)
          local texId = JArray.getInt(texArr, 0)
          GLES20.glBindTexture(OES, texId)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
          stex = STexture(texId)
          decSurface = SurfaceC(stex)
          local stm = JArray.newInstance(FloatT, 16)

          muxer = MediaMuxer(vidTmp, 0)
          local einfo = MediaCodec.BufferInfo()
          local started, track = false, -1
          local lastPts = -1
          local wrote = false

          -- takes finished pieces out of the encoder; returns true when the encoder is completely done
          local function drainEncoder(timeoutUs)
              while true do
                  local eo = enc.dequeueOutputBuffer(einfo, timeoutUs)
                  if eo == -2 then
                      track = muxer.addTrack(enc.getOutputFormat())
                      muxer.start()
                      started = true
                  elseif eo >= 0 then
                      local ob = enc.getOutputBuffer(eo)
                      local isConfig = flagIs(einfo.flags, 2)
                      if started and (not isConfig) and einfo.size > 0 then
                          local np = einfo.presentationTimeUs
                          if np <= lastPts then np = lastPts + 1 end
                          lastPts = np
                          einfo.presentationTimeUs = np
                          muxer.writeSampleData(track, ob, einfo)
                          wrote = true
                      end
                      enc.releaseOutputBuffer(eo, false)
                      if flagIs(einfo.flags, 4) then return true end
                  else
                      return false
                  end
              end
          end

          local offsetUs = 0
          for k, uri in ipairs(uris) do
              checkCancel()
              local pfd = ctx.getContentResolver().openFileDescriptor(uri, "r")
              local ex = MediaExtractor()
              local clipOk, clipErr = pcall(function()
                  ex.setDataSource(pfd.getFileDescriptor())
                  local vIdx, vFmt = -1, nil
                  for i = 0, ex.getTrackCount() - 1 do
                      local f = ex.getTrackFormat(i)
                      if tostring(f.getString("mime")):sub(1, 6) == "video/" then
                          vIdx = i
                          vFmt = f
                          break
                      end
                  end
                  if vIdx < 0 then error("this file has no video") end
                  ex.selectTrack(vIdx)
                  local pr = probes[k]
                  local w, h, rot = pr.w, pr.h, pr.rot
                  local dispW, dispH = w, h
                  if rot == 90 or rot == 270 then dispW, dispH = h, w end

                  -- where the picture goes: turned the right way, as big as possible, in the middle
                  local sc = math.min(tw / dispW, th / dispH)
                  local ang = -rot * math.pi / 180
                  local ca, sa = math.cos(ang), math.sin(ang)
                  local pos = {}
                  for _, c in ipairs({ { -w / 2, -h / 2 }, { w / 2, -h / 2 }, { -w / 2, h / 2 }, { w / 2, h / 2 } }) do
                      local x = c[1] * ca - c[2] * sa
                      local y = c[1] * sa + c[2] * ca
                      pos[#pos + 1] = x * sc / (tw / 2)
                      pos[#pos + 1] = y * sc / (th / 2)
                  end
                  local posBuf = mkFloatBuf(pos)

                  dec = MediaCodec.createDecoderByType(pr.vmime)
                  dec.configure(vFmt, decSurface, nil, 0)
                  dec.start()
                  local info = MediaCodec.BufferInfo()
                  local inDone, decDone = false, false
                  local lastTs = -1
                  local clipStart = nil
                  local lastRel = 0
                  local frames = 0
                  local frameUs = floor(1000000 / ((pr.fps and pr.fps > 0) and pr.fps or fps))

                  while not decDone do
                      checkCancel()
                      if not inDone then
                          local ii = dec.dequeueInputBuffer(1000)
                          if ii >= 0 then
                              local ib = dec.getInputBuffer(ii)
                              local n = ex.readSampleData(ib, 0)
                              if n < 0 then
                                  dec.queueInputBuffer(ii, 0, 0, 0, 4)
                                  inDone = true
                              else
                                  dec.queueInputBuffer(ii, 0, n, ex.getSampleTime(), 0)
                                  ex.advance()
                              end
                          end
                      end

                      local oi = dec.dequeueOutputBuffer(info, 1000)
                      if oi >= 0 then
                          local rendered = info.size > 0
                          dec.releaseOutputBuffer(oi, rendered)
                          if rendered then
                              local got = false
                              for tries = 1, 400 do
                                  stex.updateTexImage()
                                  local ts = stex.getTimestamp()
                                  if ts ~= lastTs then
                                      lastTs = ts
                                      got = true
                                      break
                                  end
                                  Thread.sleep(3)
                              end
                              if got then
                                  if clipStart == nil then clipStart = info.presentationTimeUs end
                                  local rel = info.presentationTimeUs - clipStart
                                  if rel < 0 then rel = 0 end
                                  stex.getTransformMatrix(stm)
                                  GLES20.glViewport(0, 0, tw, th)
                                  GLES20.glClearColor(0.0, 0.0, 0.0, 1.0)
                                  GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
                                  GLES20.glUseProgram(prog)
                                  GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
                                  GLES20.glBindTexture(OES, texId)
                                  GLES20.glUniformMatrix4fv(stLoc, 1, false, stm, 0)
                                  GLES20.glEnableVertexAttribArray(posLoc)
                                  GLES20.glVertexAttribPointer(posLoc, 2, GLES20.GL_FLOAT, false, 8, posBuf)
                                  GLES20.glEnableVertexAttribArray(tcLoc)
                                  GLES20.glVertexAttribPointer(tcLoc, 2, GLES20.GL_FLOAT, false, 8, tcBuf)
                                  GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
                                  EGLExt.eglPresentationTimeANDROID(dpy, eglSurf, (offsetUs + rel) * 1000)
                                  EGL14.eglSwapBuffers(dpy, eglSurf)
                                  frames = frames + 1
                                  lastRel = rel
                                  if onProgress then onProgress((offsetUs + rel) * 78 / totalUs) end
                              end
                          end
                          if flagIs(info.flags, 4) then decDone = true end
                      end
                      drainEncoder(0)
                  end
                  pcall(function() dec.stop() end)
                  pcall(function() dec.release() end)
                  dec = nil
                  if frames == 0 then error("no video picture could be read from this file") end
                  clipDurs[k] = lastRel + frameUs
                  offsetUs = offsetUs + clipDurs[k]
              end)
              pcall(function() if dec then dec.stop() end end)
              pcall(function() if dec then dec.release() end end)
              dec = nil
              pcall(function() ex.release() end)
              pcall(function() pfd.close() end)
              if not clipOk then
                  if tostring(clipErr):find("Cancelled", 1, true) then error(clipErr, 0) end
                  error("File " .. k .. ": " .. tostring(clipErr), 0)
              end
          end

          enc.signalEndOfInputStream()
          local waits = 0
          while not drainEncoder(10000) do
              checkCancel()
              waits = waits + 1
              if waits > 3000 then error("The video encoder is not responding") end
          end
          pcall(function() enc.stop() end)
          pcall(function() enc.release() end)
          enc = nil
          if wrote then muxer.stop() end
          muxer.release()
          muxer = nil
          if not wrote then error("The videos could not be converted on this device") end

          -- ---------- sound ----------
          local anyAudio = false
          for _, p in ipairs(probes) do if p.hasAudio then anyAudio = true end end
          local audioPath = nil
          if anyAudio then
              local rate, ch = 0, 1
              for _, p in ipairs(probes) do
                  if p.hasAudio then
                      if p.arate > rate then rate = p.arate end
                      if p.ach > ch then ch = p.ach end
                  end
              end
              if rate > 48000 then rate = 48000 end
              if ch > 2 then ch = 2 end
              File(pcmAll).delete()
              local cumUs, cumFrames = 0, 0
              for k, uri in ipairs(uris) do
                  checkCancel()
                  cumUs = cumUs + clipDurs[k]
                  local need = floor(cumUs * rate / 1000000 + 0.5) - cumFrames
                  if need > 0 then
                      local written = 0
                      if probes[k].hasAudio then
                          local fd = ctx.getContentResolver().openFileDescriptor(uri, "r")
                          local pcm = tmpFile("mgvp_" .. stamp .. "_" .. k .. ".pcm")
                          temps[#temps + 1] = pcm
                          local okd, r, c = pcall(decodeAudioToPcm, fd, pcm, nil, 0, true)
                          if (not okd) and tostring(r):find("Cancelled", 1, true) then error(r, 0) end
                          if okd and r ~= nil then
                              written = appendPcm(pcmAll, pcm, r, c, rate, ch, need)
                          end
                          File(pcm).delete()
                      end
                      if written < need then appendSilence(pcmAll, need - written, ch) end
                      cumFrames = cumFrames + need
                  end
                  if onProgress then onProgress(78 + k / #uris * 12) end
              end
              encodePcmToM4a(pcmAll, audTmp, rate, ch, 192000, function(p)
                  if onProgress then onProgress(90 + p * 0.06) end
              end)
              audioPath = audTmp
          end

          -- ---------- picture and sound into one file ----------
          muxPictureAndSoundFiles(vidTmp, audioPath, outPath)
      end)

      pcall(function() if dec then dec.stop() end end)
      pcall(function() if dec then dec.release() end end)
      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() if stex then stex.release() end end)
      pcall(function() if decSurface then decSurface.release() end end)
      pcall(function()
          if dpy then
              EGL14.eglMakeCurrent(dpy, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
              if eglSurf then EGL14.eglDestroySurface(dpy, eglSurf) end
              if eglCtx then EGL14.eglDestroyContext(dpy, eglCtx) end
              EGL14.eglReleaseThread()
          end
      end)
      pcall(function() if encSurface then encSurface.release() end end)
      for _, t in ipairs(temps) do
          pcall(function() File(t).delete() end)
      end
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  -- Merge Video: lossless joining when the clips match, otherwise every clip is converted to one format
  local function mergeVideoAuto(uris, outPath, onProgress, stamp)
      local probes = {}
      for k, uri in ipairs(uris) do
          local okp, p = pcall(probeMedia, uri)
          if not okp then error("File " .. k .. " could not be read: " .. tostring(p), 0) end
          if not p.hasVideo then
              error("File " .. k .. " has no video. Use Merge Audio for audio files", 0)
          end
          probes[k] = p
      end
      if canRemuxVideos(probes) then
          local okr, errr = pcall(mergeVideoFiles, uris, outPath, onProgress)
          if okr then return end
          if tostring(errr):find("Cancelled", 1, true) then error(errr, 0) end
          -- joining as they are did not work: convert instead
      end
      mergeVideoTranscode(uris, probes, outPath, onProgress, stamp)
  end

  -- Chooses an H.264 encoder that really accepts the wanted bitrate. Some phones' hardware encoder refuses to go
  -- below about 2.5 Mbps and then makes a huge file; in that case the software encoder is used.
  local function pickAvcEncoder(w, h, bitrate)
      local JArray = luajava.bindClass("java.lang.reflect.Array")
      local hard, soft = nil, nil
      pcall(function()
          local MCL = luajava.bindClass("android.media.MediaCodecList")
          local list = luajava.new(MCL, 0)
          local infos = list.getCodecInfos()
          for i = 0, JArray.getLength(infos) - 1 do
              local info = JArray.get(infos, i)
              if info.isEncoder() then
                  local types = info.getSupportedTypes()
                  local hasAvc = false
                  for q = 0, JArray.getLength(types) - 1 do
                      if tostring(JArray.get(types, q)) == "video/avc" then hasAvc = true end
                  end
                  if hasAvc then
                      local vcap = info.getCapabilitiesForType("video/avc").getVideoCapabilities()
                      local rng = vcap.getBitrateRange()
                      local lo = tonumber(tostring(rng.getLower()))
                      local hi = tonumber(tostring(rng.getUpper()))
                      if lo and hi and bitrate >= lo and bitrate <= hi and vcap.isSizeSupported(w, h) then
                          local name = tostring(info.getName())
                          local isSoft = name:find("^c2%.android%.") or name:find("^OMX%.google%.") or name:find("^c2%.google%.")
                          if isSoft then soft = soft or name else hard = hard or name end
                      end
                  end
              end
          end
      end)
      local name = hard or soft
      if name then
          local ok, enc = pcall(function() return MediaCodec.createByCodecName(name) end)
          if ok and enc then return enc, name end
      end
      return MediaCodec.createEncoderByType("video/avc"), "default"
  end

  -- ===== Audio to Video: pictures with transitions and slow motion, as long as the audio =====
  local function audioToVideoFile(audioUri, picUris, outPath, o, onProgress, stamp)
      local JArray = luajava.bindClass("java.lang.reflect.Array")
      local IntT = luajava.bindClass("java.lang.Integer").TYPE
      local ClassC = luajava.bindClass("java.lang.Class")
      local EGL14 = luajava.bindClass("android.opengl.EGL14")
      local EGLExt = luajava.bindClass("android.opengl.EGLExt")
      local GLES20 = luajava.bindClass("android.opengl.GLES20")
      local GLUtils = luajava.bindClass("android.opengl.GLUtils")
      local BitmapFactory = luajava.bindClass("android.graphics.BitmapFactory")
      local BitmapC = luajava.bindClass("android.graphics.Bitmap")
      local MatrixC = luajava.bindClass("android.graphics.Matrix")
      local floor, min, max = math.floor, math.min, math.max

      local function mkIntArr(list)
          local a = JArray.newInstance(IntT, #list)
          for i, v in ipairs(list) do JArray.setInt(a, i - 1, v) end
          return a
      end
      local function mkFloatBuf(list)
          local bb = ByteBuffer.allocateDirect(#list * 4)
          bb.order(ByteOrder.nativeOrder())
          local fbuf = bb.asFloatBuffer()
          for _, v in ipairs(list) do fbuf.put(v) end
          fbuf.position(0)
          return fbuf
      end
      local function compile(kind, src)
          local sh = GLES20.glCreateShader(kind)
          GLES20.glShaderSource(sh, src)
          GLES20.glCompileShader(sh)
          local st = mkIntArr({ 0 })
          GLES20.glGetShaderiv(sh, GLES20.GL_COMPILE_STATUS, st, 0)
          if JArray.getInt(st, 0) == 0 then
              error("Shader compile failed: " .. tostring(GLES20.glGetShaderInfoLog(sh)))
          end
          return sh
      end

      local vidTmp = tmpFile("a2v_" .. stamp .. ".mp4")
      local pcmTmp = tmpFile("a2va_" .. stamp .. ".pcm")
      local audTmp = tmpFile("a2va_" .. stamp .. ".m4a")
      local temps = { vidTmp, pcmTmp, audTmp }
      local enc, muxer, encSurface = nil, nil, nil
      local dpy, eglCtx, eglSurf = nil, nil, nil
      local cache = {}          -- picture number -> { fg, bg, w, h }

      local stage = "starting"
      local ok, err = pcall(function()
          local n = #picUris
          if n == 0 then error("Add at least one picture first") end
          stage = "reading the sound file"

          -- ---------- 1) the sound: used as it is when it is AAC, otherwise converted ----------
          -- every sound goes the same proven way: decoded, then saved again as AAC (a few seconds of work).
          -- Copying an AAC file straight into the video gave a silent video for some files.
          local ap = probeMedia(audioUri)
          if not ap.hasAudio then error("The selected file has no sound") end
          local durUs = 0
          local audioSource = audTmp
          stage = "converting the sound"
          do
              local fd = ctx.getContentResolver().openFileDescriptor(audioUri, "r")
              local r, c = decodeAudioToPcm(fd, pcmTmp, function(p) if onProgress then onProgress(p * 0.10) end end,
                                            getMediaDuration(audioUri), false)
              local frames = floor(File(pcmTmp).length() / (2 * c))
              durUs = floor(frames * 1000000 / r)
              encodePcmToM4a(pcmTmp, audTmp, r, c, 192000, function(p) if onProgress then onProgress(10 + p * 0.05) end end)
              if File(audTmp).length() < 1000 then error("The sound could not be prepared") end
          end
          if durUs <= 0 then error("The length of the audio could not be found") end
          if onProgress then onProgress(15) end

          stage = "setting up the video encoder"
          -- ---------- 2) video settings ----------
          local shapes = { { 1280, 720 }, { 1920, 1080 }, { 720, 1280 }, { 720, 720 } }
          local sp = shapes[(o.a2vShape or 0) + 1] or shapes[1]
          local tw, th = sp[1], sp[2]
          local fps = 30
          local fitMode = o.a2vFit or 0          -- 0 blurred background, 1 black bars, 2 fill (crop)
          local motion = o.a2vMotion or 0        -- 0 zoom and pan, 1 slow zoom, 2 none
          local transSel = o.a2vTrans or 0       -- 0 mixed, 1 fade, 2 slide, 3 zoom, 4 slide up, 5 none
          local timeSel = o.a2vTime or 0         -- 0 fit to the audio, otherwise seconds each
          local durS = durUs / 1000000
          local totalFrames = math.ceil(durS * fps)
          local slot
          if timeSel == 0 then
              slot = durS / n
          else
              slot = ({ 3, 5, 8, 10 })[timeSel] or 5
          end
          local trD = min(0.9, slot * 0.35)
          if transSel == 5 then trD = 0 end

          -- pictures hardly move, so far fewer bits are needed than for a film: a small file that still looks sharp
          local perPixel = ({ 0.040, 0.022, 0.075 })[(o.a2vQuality or 0) + 1] or 0.040
          local bitrate = floor(tw * th * fps * perPixel)
          if bitrate < 500000 then bitrate = 500000 end
          local function buildFormat(vbr)
              local ef = MediaFormat.createVideoFormat("video/avc", tw, th)
              ef.setInteger("color-format", 2130708361)
              ef.setInteger("bitrate", bitrate)
              ef.setInteger("frame-rate", fps)
              ef.setInteger("i-frame-interval", 2)
              if vbr then ef.setInteger("bitrate-mode", 1) end
              return ef
          end
          local encName
          enc, encName = pickAvcEncoder(tw, th, bitrate)
          local cfgOk = pcall(function() enc.configure(buildFormat(true), nil, nil, 1) end)
          if not cfgOk then
              pcall(function() enc.release() end)
              enc, encName = pickAvcEncoder(tw, th, bitrate)
              cfgOk = pcall(function() enc.configure(buildFormat(false), nil, nil, 1) end)
          end
          if not cfgOk then
              pcall(function() enc.release() end)
              enc = MediaCodec.createEncoderByType("video/avc")
              enc.configure(buildFormat(false), nil, nil, 1)
          end
          encSurface = enc.createInputSurface()
          enc.start()

          dpy = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
          local ver = mkIntArr({ 0, 0 })
          if not EGL14.eglInitialize(dpy, ver, 0, ver, 1) then error("EGL could not start") end
          local cfgAttr = mkIntArr({
              EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
              EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
              EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE })
          local cfgs = JArray.newInstance(ClassC.forName("android.opengl.EGLConfig"), 1)
          local num = mkIntArr({ 0 })
          if not EGL14.eglChooseConfig(dpy, cfgAttr, 0, cfgs, 0, 1, num, 0) then error("EGL config was not found") end
          local cfg = JArray.get(cfgs, 0)
          eglCtx = EGL14.eglCreateContext(dpy, cfg, EGL14.EGL_NO_CONTEXT,
              mkIntArr({ EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE }), 0)
          eglSurf = EGL14.eglCreateWindowSurface(dpy, cfg, encSurface, mkIntArr({ EGL14.EGL_NONE }), 0)
          if not EGL14.eglMakeCurrent(dpy, eglSurf, eglSurf, eglCtx) then error("EGL could not be made current") end

          local vs = compile(GLES20.GL_VERTEX_SHADER,
              "attribute vec2 aPos;\nattribute vec2 aTex;\nuniform vec2 uScale;\nuniform vec2 uTrans;\nvarying vec2 vTex;\nvoid main() {\n  gl_Position = vec4(aPos * uScale + uTrans, 0.0, 1.0);\n  vTex = aTex;\n}\n")
          local fs = compile(GLES20.GL_FRAGMENT_SHADER,
              "precision mediump float;\nvarying vec2 vTex;\nuniform sampler2D sTex;\nuniform float uAlpha;\nuniform float uBright;\nuniform vec2 uBlur;\nvoid main() {\n  vec4 c = texture2D(sTex, vTex);\n  if (uBlur.x > 0.0) {\n    c = c * 0.25;\n    c += texture2D(sTex, vTex + vec2(uBlur.x, 0.0)) * 0.125;\n    c += texture2D(sTex, vTex - vec2(uBlur.x, 0.0)) * 0.125;\n    c += texture2D(sTex, vTex + vec2(0.0, uBlur.y)) * 0.125;\n    c += texture2D(sTex, vTex - vec2(0.0, uBlur.y)) * 0.125;\n    c += texture2D(sTex, vTex + uBlur) * 0.0625;\n    c += texture2D(sTex, vTex - uBlur) * 0.0625;\n    c += texture2D(sTex, vTex + vec2(uBlur.x, -uBlur.y)) * 0.0625;\n    c += texture2D(sTex, vTex + vec2(-uBlur.x, uBlur.y)) * 0.0625;\n  }\n  gl_FragColor = vec4(c.rgb * uBright, c.a * uAlpha);\n}\n")
          local prog = GLES20.glCreateProgram()
          GLES20.glAttachShader(prog, vs)
          GLES20.glAttachShader(prog, fs)
          GLES20.glLinkProgram(prog)
          local lst = mkIntArr({ 0 })
          GLES20.glGetProgramiv(prog, GLES20.GL_LINK_STATUS, lst, 0)
          if JArray.getInt(lst, 0) == 0 then error("The GL program could not be linked") end
          local posLoc = GLES20.glGetAttribLocation(prog, "aPos")
          local texLoc = GLES20.glGetAttribLocation(prog, "aTex")
          local scaleLoc = GLES20.glGetUniformLocation(prog, "uScale")
          local transLoc = GLES20.glGetUniformLocation(prog, "uTrans")
          local alphaLoc = GLES20.glGetUniformLocation(prog, "uAlpha")
          local brightLoc = GLES20.glGetUniformLocation(prog, "uBright")
          local blurLoc = GLES20.glGetUniformLocation(prog, "uBlur")
          local samplerLoc = GLES20.glGetUniformLocation(prog, "sTex")
          local posBuf = mkFloatBuf({ -1, -1, 1, -1, -1, 1, 1, 1 })
          local texBuf = mkFloatBuf({ 0, 1, 1, 1, 0, 0, 1, 0 })
          GLES20.glUseProgram(prog)
          GLES20.glUniform1i(samplerLoc, 0)
          GLES20.glEnableVertexAttribArray(posLoc)
          GLES20.glVertexAttribPointer(posLoc, 2, GLES20.GL_FLOAT, false, 8, posBuf)
          GLES20.glEnableVertexAttribArray(texLoc)
          GLES20.glVertexAttribPointer(texLoc, 2, GLES20.GL_FLOAT, false, 8, texBuf)
          GLES20.glEnable(GLES20.GL_BLEND)
          GLES20.glBlendFunc(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA)
          GLES20.glViewport(0, 0, tw, th)

          -- ---------- pictures ----------
          local function newTexture(bmp)
              local t = mkIntArr({ 0 })
              GLES20.glGenTextures(1, t, 0)
              local id = JArray.getInt(t, 0)
              GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, id)
              GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
              GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
              GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
              GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
              GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bmp, 0)
              return id
          end
          local function freeTexture(id)
              GLES20.glDeleteTextures(1, mkIntArr({ id }), 0)
          end

          local function loadPicture(k)
              local uri = Uri.parse(picUris[k])
              local resolver = ctx.getContentResolver()
              local bo = BitmapFactory.Options()
              bo.inJustDecodeBounds = true
              local is1 = resolver.openInputStream(uri)
              BitmapFactory.decodeStream(is1, nil, bo)
              is1.close()
              local ow, oh = bo.outWidth, bo.outHeight
              if ow <= 0 or oh <= 0 then error("Picture " .. k .. " could not be opened") end
              local limit = max(tw, th) * 1.25
              local sample = 1
              while ow / sample > limit or oh / sample > limit do sample = sample * 2 end
              local bo2 = BitmapFactory.Options()
              bo2.inSampleSize = sample
              local is2 = resolver.openInputStream(uri)
              local bmp = BitmapFactory.decodeStream(is2, nil, bo2)
              is2.close()
              if bmp == nil then error("Picture " .. k .. " could not be opened") end
              -- turn it the way the camera held it
              local deg = 0
              pcall(function()
                  local ExifC = luajava.bindClass("android.media.ExifInterface")
                  local is3 = resolver.openInputStream(uri)
                  local exif = luajava.new(ExifC, is3)
                  local orient = exif.getAttributeInt("Orientation", 1)
                  is3.close()
                  if orient == 6 then deg = 90 elseif orient == 3 then deg = 180 elseif orient == 8 then deg = 270 end
              end)
              if deg ~= 0 then
                  local m = MatrixC()
                  m.postRotate(deg)
                  local rb = BitmapC.createBitmap(bmp, 0, 0, bmp.getWidth(), bmp.getHeight(), m, true)
                  bmp.recycle()
                  bmp = rb
              end
              local w, h = bmp.getWidth(), bmp.getHeight()
              -- bring it close to the size it is shown at, so the text and the details stay crisp
              local kk = (fitMode == 2) and max(tw / w, th / h) or min(tw / w, th / h)
              local wantW, wantH = floor(w * kk * 1.1 + 0.5), floor(h * kk * 1.1 + 0.5)
              if wantW < w * 0.8 and wantH < h * 0.8 then
                  local sb = BitmapC.createScaledBitmap(bmp, max(2, wantW), max(2, wantH), true)
                  bmp.recycle()
                  bmp = sb
                  w, h = bmp.getWidth(), bmp.getHeight()
              end
              local item = { w = w, h = h }
              item.fg = newTexture(bmp)
              if fitMode == 0 then
                  -- blur: shrink in halves (every step averages, no blocks), then grow back gently
                  local cur, cw, chh, owned = bmp, w, h, false
                  local targetW = max(8, floor(w / 24))
                  while cw > targetW * 1.01 do
                      local nw = max(targetW, floor(cw / 2))
                      local nh = max(4, floor(nw * h / w + 0.5))
                      local nb = BitmapC.createScaledBitmap(cur, nw, nh, true)
                      if owned then cur.recycle() end
                      cur, cw, chh, owned = nb, nw, nh, true
                  end
                  for _ = 1, 3 do
                      local nb = BitmapC.createScaledBitmap(cur, cw * 2, chh * 2, true)
                      if owned then cur.recycle() end
                      cur, cw, chh, owned = nb, cw * 2, chh * 2, true
                  end
                  item.bg = newTexture(cur)
                  item.bx, item.by = 1.4 / cw, 1.4 / chh
                  if owned then cur.recycle() end
              end
              bmp.recycle()
              return item
          end
          local function getPicture(k)
              local it = cache[k]
              if it == nil then
                  it = loadPicture(k)
                  cache[k] = it
              end
              return it
          end
          local function dropOthers(keepA, keepB)
              for k, it in pairs(cache) do
                  if k ~= keepA and k ~= keepB then
                      freeTexture(it.fg)
                      if it.bg then freeTexture(it.bg) end
                      cache[k] = nil
                  end
              end
          end

          local function drawQuad(tex, sx, sy, tx, ty, alpha, bright, bx, by)
              GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, tex)
              GLES20.glUniform2f(blurLoc, bx or 0, by or 0)
              GLES20.glUniform2f(scaleLoc, sx, sy)
              GLES20.glUniform2f(transLoc, tx, ty)
              GLES20.glUniform1f(alphaLoc, alpha)
              GLES20.glUniform1f(brightLoc, bright)
              GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
          end

          local function ease(q)
              if q < 0 then q = 0 elseif q > 1 then q = 1 end
              return q * q * (3 - 2 * q)
          end

          -- one picture: blurred background (optional), then the picture itself with its slow movement
          local function drawPicture(k, p, ox, oy, zoomMul, alpha, bright)
              local it = getPicture(k)
              local kContain = min(tw / it.w, th / it.h)
              local kCover = max(tw / it.w, th / it.h)
              local kk = (fitMode == 2) and kCover or kContain
              local sx, sy = it.w * kk / tw, it.h * kk / th
              if fitMode == 0 and it.bg then
                  local bx, by = it.w * kCover / tw, it.h * kCover / th
                  drawQuad(it.bg, bx * zoomMul, by * zoomMul, ox, oy, alpha, bright * 0.6, it.bx, it.by)
              end
              local z, mx, my = 1, 0, 0
              if motion ~= 2 then
                  -- a picture shown whole slowly grows to full size; only "fill the screen" zooms into the picture
                  if fitMode == 2 then z = 1 + 0.09 * ease(p) else z = 0.93 + 0.07 * ease(p) end
                  if motion == 0 then
                      local dir = (k - 1) % 4
                      local pan = 0.035 * (ease(p) - 0.5)
                      if dir == 0 then mx = pan elseif dir == 1 then mx = -pan elseif dir == 2 then my = pan else my = -pan end
                  end
              end
              drawQuad(it.fg, sx * z * zoomMul, sy * z * zoomMul, ox + mx, oy + my, alpha, bright)
          end

          -- ---------- encoder output ----------
          muxer = MediaMuxer(vidTmp, 0)
          local einfo = MediaCodec.BufferInfo()
          local started, track = false, -1
          local lastPts = -1
          local wrote = false
          local function drainEncoder(timeoutUs)
              while true do
                  local eo = enc.dequeueOutputBuffer(einfo, timeoutUs)
                  if eo == -2 then
                      track = muxer.addTrack(enc.getOutputFormat())
                      muxer.start()
                      started = true
                  elseif eo >= 0 then
                      local ob = enc.getOutputBuffer(eo)
                      local isConfig = flagIs(einfo.flags, 2)
                      if started and (not isConfig) and einfo.size > 0 then
                          local np = einfo.presentationTimeUs
                          if np <= lastPts then np = lastPts + 1 end
                          lastPts = np
                          einfo.presentationTimeUs = np
                          muxer.writeSampleData(track, ob, einfo)
                          wrote = true
                      end
                      enc.releaseOutputBuffer(eo, false)
                      if flagIs(einfo.flags, 4) then return true end
                  else
                      return false
                  end
              end
          end

          stage = "drawing the pictures"
          -- ---------- 3) every frame ----------
          local fadeS = 0.6
          for fr = 0, totalFrames - 1 do
              if fr % 8 == 0 then checkCancel() end
              local t = fr / fps
              local s = floor(t / slot)
              local idx = s % n + 1
              local u = t - s * slot
              local hasNext = ((s + 1) * slot) < (durS - 0.05)
              local nextIdx = (s + 1) % n + 1
              if n == 1 then hasNext = false end

              -- gentle fade in at the start and out at the end
              local bright = 1
              if t < fadeS then bright = ease(t / fadeS) end
              if durS - t < fadeS then bright = min(bright, ease((durS - t) / fadeS)) end

              dropOthers(idx, hasNext and nextIdx or idx)
              GLES20.glClearColor(0.0, 0.0, 0.0, 1.0)
              GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)

              -- movement progress of a picture: one slow sweep, or a gentle breathing when it stays long
              local function motionP(tt, wS, wE)
                  local len = wE - wS
                  if len > 16 then return 0.5 - 0.5 * math.cos(2 * math.pi * (tt - wS) / 14) end
                  local q = (tt - wS) / len
                  if q < 0 then q = 0 elseif q > 1 then q = 1 end
                  return q
              end
              local winS = s * slot - ((s > 0) and trD or 0)
              local pCur = motionP(t, winS, (s + 1) * slot)

              local inTrans = hasNext and trD > 0 and u >= slot - trD
              if not inTrans then
                  drawPicture(idx, pCur, 0, 0, 1, 1, bright)
              else
                  local q = ease((u - (slot - trD)) / trD)
                  local style = transSel
                  if style == 0 then style = ({ 1, 2, 3, 4 })[s % 4 + 1] end
                  local winN = (s + 1) * slot - trD
                  local pNext = motionP(t, winN, (s + 2) * slot)
                  if style == 1 then            -- fade
                      drawPicture(idx, pCur, 0, 0, 1, 1, bright)
                      drawPicture(nextIdx, pNext, 0, 0, 1, q, bright)
                  elseif style == 2 then        -- slide sideways
                      drawPicture(idx, pCur, -2 * q, 0, 1, 1, bright)
                      drawPicture(nextIdx, pNext, 2 * (1 - q), 0, 1, 1, bright)
                  elseif style == 3 then        -- zoom through
                      drawPicture(nextIdx, pNext, 0, 0, 0.85 + 0.15 * q, 1, bright)
                      drawPicture(idx, pCur, 0, 0, 1 + 0.6 * q, 1 - q, bright)
                  else                          -- slide up
                      drawPicture(idx, pCur, 0, 2 * q, 1, 1, bright)
                      drawPicture(nextIdx, pNext, 0, -2 * (1 - q), 1, 1, bright)
                  end
              end
              EGLExt.eglPresentationTimeANDROID(dpy, eglSurf, floor(fr * 1000000000 / fps))
              EGL14.eglSwapBuffers(dpy, eglSurf)
              drainEncoder(0)
              if onProgress and fr % 15 == 0 then onProgress(15 + fr * 80 / totalFrames) end
          end

          enc.signalEndOfInputStream()
          local waits = 0
          while not drainEncoder(10000) do
              checkCancel()
              waits = waits + 1
              if waits > 3000 then error("The video encoder is not responding") end
          end
          pcall(function() enc.stop() end)
          pcall(function() enc.release() end)
          enc = nil
          if wrote then muxer.stop() end
          muxer.release()
          muxer = nil
          if not wrote then error("The video could not be made on this device") end

          if onProgress then onProgress(96) end
          stage = "joining picture and sound"
          muxPictureAndSoundFiles(vidTmp, audioSource, outPath)
      end)

      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function()
          if dpy then
              for k, it in pairs(cache) do
                  pcall(function() GLES20.glDeleteTextures(1, mkIntArr({ it.fg }), 0) end)
                  if it.bg then pcall(function() GLES20.glDeleteTextures(1, mkIntArr({ it.bg }), 0) end) end
              end
              EGL14.eglMakeCurrent(dpy, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
              if eglSurf then EGL14.eglDestroySurface(dpy, eglSurf) end
              if eglCtx then EGL14.eglDestroyContext(dpy, eglCtx) end
              EGL14.eglReleaseThread()
          end
      end)
      pcall(function() if encSurface then encSurface.release() end end)
      for _, t in ipairs(temps) do
          pcall(function() File(t).delete() end)
      end
      if not ok then
          pcall(function() File(outPath).delete() end)
          if tostring(err):find("Cancelled", 1, true) then error(err, 0) end
          error("[" .. stage .. "] " .. tostring(err), 0)
      end
  end

  -- ===== Video to Audio: the whole sound of a video as an M4A (AAC) or WAV file =====
  local function videoToAudioFile(videoUri, outPath, fmt, onProgress, stamp, durationMs)
      local pcm = tmpFile("v2a_" .. stamp .. ".pcm")
      local ok, err = pcall(function()
          local fd = ctx.getContentResolver().openFileDescriptor(videoUri, "r")
          local rate, ch = decodeAudioToPcm(fd, pcm, function(p) if onProgress then onProgress(p * 0.80) end end, durationMs, false)
          ch = ch or 2
          if fmt <= 2 then
              local kbps = ({ 128000, 192000, 256000 })[fmt + 1] or 192000
              if ch == 1 then kbps = floor(kbps / 2) end
              encodePcmToM4a(pcm, outPath, rate, ch, kbps, function(p) if onProgress then onProgress(80 + p * 0.19) end end)
          else
              local dataLen = File(pcm).length()
              local fw = assert(io.open(outPath, "wb"))
              local fr = assert(io.open(pcm, "rb"))
              fw:write(string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", 36 + dataLen, "WAVE", "fmt ", 16, 1, ch,
                                   rate, rate * ch * 2, ch * 2, 16, "data", dataLen))
              local left = dataLen
              while left > 0 do
                  checkCancel()
                  local d = fr:read(math.min(1048576, left))
                  if not d or #d == 0 then break end
                  fw:write(d)
                  left = left - #d
                  if onProgress then onProgress(80 + (dataLen - left) * 19 / dataLen) end
              end
              fr:close()
              fw:close()
          end
      end)
      pcall(function() File(pcm).delete() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function resamplePcmFile(inPath, outPath, ch, factor, onProgress)
      local floor = math.floor
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local fb = 2 * ch
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          local outFrames = floor(inFrames / factor)
          if outFrames <= 0 then error("There is no audio to change") end
          local fmtCache = {}
          local function fmtFor(n)
              local f = fmtCache[n]
              if f == nil then
                  f = "<" .. srep("h", n)
                  fmtCache[n] = f
              end
              return f
          end
          local out = {}
          local i = 0
          while i < outFrames do
              checkCancel()
              local n = math.min(2048, outFrames - i)
              local startIn = floor(i * factor)
              local endIn = floor((i + n - 1) * factor) + 1
              if endIn > inFrames - 1 then endIn = inFrames - 1 end
              fin:seek("set", startIn * fb)
              local data = fin:read((endIn - startIn + 1) * fb)
              if not data then break end
              local got = floor(#data / fb)
              if got <= 0 then break end
              local vals = { sunpack(fmtFor(got * ch), data) }
              local last = got - 1
              if ch == 2 then
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      local p1, p2 = rel * 2, rel2 * 2
                      local a, b = vals[p1 + 1], vals[p2 + 1]
                      out[k * 2 + 1] = (a + (b - a) * fr + 0.5) // 1
                      a, b = vals[p1 + 2], vals[p2 + 2]
                      out[k * 2 + 2] = (a + (b - a) * fr + 0.5) // 1
                  end
              elseif ch == 1 then
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      local a, b = vals[rel + 1], vals[rel2 + 1]
                      out[k + 1] = (a + (b - a) * fr + 0.5) // 1
                  end
              else
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      for c = 1, ch do
                          local a = vals[rel * ch + c]
                          local b = vals[rel2 * ch + c]
                          out[k * ch + c] = (a + (b - a) * fr + 0.5) // 1
                      end
                  end
              end
              local cnt = n * ch
              fout:write(spack(fmtFor(cnt), tunpack(out, 1, cnt)))
              i = i + n
              if onProgress then onProgress(i * 100 / outFrames) end
          end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
  end

  local function speedAudioToM4a(pfd, outPath, factor, onProgress, durationMs, stamp)
      local pcm = tmpFile("spd_" .. stamp .. ".pcm")
      local pcm2 = tmpFile("spd2_" .. stamp .. ".pcm")
      local ok, err = pcall(function()
          local rate, ch = decodeAudioToPcm(pfd, pcm, function(p)
              if onProgress then onProgress(p * 0.4) end
          end, durationMs, false)
          resamplePcmFile(pcm, pcm2, ch, factor, function(p)
              if onProgress then onProgress(40 + p * 0.3) end
          end)
          encodePcmToM4a(pcm2, outPath, rate, ch, 128000, function(p)
              if onProgress then onProgress(70 + p * 0.29) end
          end)
      end)
      pcall(function() File(pcm).delete() end)
      pcall(function() File(pcm2).delete() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function wsolaStretchPcm(inPath, outPath, ch, rate, s, onProgress)
      local floor = math.floor
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local N = (rate >= 32000) and 2048 or 1024
      local Hs = floor(N / 2)
      local Ha = Hs / s
      local tol = floor(N / 4)
      local D = (rate >= 32000) and 8 or 4
      local fb = 2 * ch
      local monoPath = outPath .. ".mono"
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local fm = nil
      local fmtCache = {}
      local function fmtFor(n)
          local f = fmtCache[n]
          if f == nil then
              f = "<" .. srep("h", n)
              fmtCache[n] = f
          end
          return f
      end
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          if inFrames < N * 2 then error("The audio is too short for a scale change") end
          fin:seek("set", 0)

          -- a small mono copy (every D-th frame) used to find the best joining points
          local fmw = assert(io.open(monoPath, "wb"))
          local blockFrames = D * 2048
          local pos = 0
          while pos < inFrames do
              checkCancel()
              local n = math.min(blockFrames, inFrames - pos)
              local data = fin:read(n * fb)
              if not data then break end
              local got = floor(#data / fb)
              if got <= 0 then break end
              local vals = { sunpack(fmtFor(got * ch), data) }
              local outv = {}
              local cnt = 0
              if ch == 2 then
                  for i = 0, got - 1, D do
                      cnt = cnt + 1
                      outv[cnt] = (vals[i * 2 + 1] + vals[i * 2 + 2]) // 2
                  end
              elseif ch == 1 then
                  for i = 0, got - 1, D do
                      cnt = cnt + 1
                      outv[cnt] = vals[i + 1]
                  end
              else
                  for i = 0, got - 1, D do
                      local sum = 0
                      for c = 1, ch do sum = sum + vals[i * ch + c] end
                      cnt = cnt + 1
                      outv[cnt] = sum // ch
                  end
              end
              if cnt > 0 then fmw:write(spack(fmtFor(cnt), tunpack(outv, 1, cnt))) end
              pos = pos + got
          end
          fmw:close()
          fm = assert(io.open(monoPath, "rb"))
          local monoLen = floor(fm:seek("end") / 2)

          local function readMono(startIdx, count)
              if startIdx >= 0 and startIdx + count <= monoLen then
                  fm:seek("set", startIdx * 2)
                  local data = fm:read(count * 2)
                  if data and #data == count * 2 then
                      return { sunpack(fmtFor(count), data) }
                  end
              end
              local t = {}
              for i = 1, count do t[i] = 0 end
              local from = startIdx
              local skip = 0
              if from < 0 then skip = -from; from = 0 end
              if from >= monoLen then return t end
              local take = math.min(count - skip, monoLen - from)
              if take <= 0 then return t end
              fm:seek("set", from * 2)
              local data = fm:read(take * 2)
              if not data then return t end
              local got = floor(#data / 2)
              if got <= 0 then return t end
              local vals = { sunpack(fmtFor(got), data) }
              for i = 1, got do t[skip + i] = vals[i] end
              return t
          end

          -- Hann window, repeated for every channel so the loops below stay flat
          local winE = {}
          for i = 0, N - 1 do
              local w = 0.5 - 0.5 * math.cos(2 * math.pi * i / N)
              for c = 1, ch do winE[i * ch + c] = w end
          end

          local Mdec = floor(Hs / D)
          local tolDec = floor(tol / D)
          local outTarget = floor(inFrames * s)
          local fmtN = fmtFor(N * ch)
          local fmtH = fmtFor(Hs * ch)
          local cntH = Hs * ch
          local tail = {}
          for i = 1, cntH do tail[i] = 0 end
          local out = {}

          -- candidate shifts are tried from the middle outwards, so a good match is found first
          -- and the worse ones can be dropped early
          local order = { tolDec }
          for d = 1, tolDec do
              order[#order + 1] = tolDec - d
              order[#order + 1] = tolDec + d
          end
          local nOrder = #order

          local written = 0
          local prevPos = 0
          local k = 0
          while written < outTarget do
              checkCancel()
              local nominal = floor(k * Ha)
              local posIn
              if k == 0 then
                  posIn = 0
              else
                  local target = readMono(floor((prevPos + Hs) / D), Mdec)
                  local nomDec = floor(nominal / D)
                  local cand = readMono(nomDec - tolDec, 2 * tolDec + Mdec)
                  local best, bestOff = nil, tolDec
                  for oi = 1, nOrder do
                      local off = order[oi]
                      local sum = 0
                      local i = 1
                      while i <= Mdec do
                          local e = i + 15
                          if e > Mdec then e = Mdec end
                          for q = i, e do
                              local d = cand[off + q] - target[q]
                              if d < 0 then d = -d end
                              sum = sum + d
                          end
                          if best ~= nil and sum >= best then break end
                          i = e + 1
                      end
                      if best == nil or sum < best then
                          best = sum
                          bestOff = off
                          if sum == 0 then break end
                      end
                  end
                  posIn = nominal + (bestOff - tolDec) * D
              end
              if posIn < 0 then posIn = 0 end
              if posIn > inFrames - N then
                  if nominal > inFrames - N then break end
                  posIn = inFrames - N
              end

              fin:seek("set", posIn * fb)
              local data = fin:read(N * fb)
              if not data or #data < N * fb then break end
              local x = { sunpack(fmtN, data) }

              for j = 1, cntH do
                  local v = tail[j] + winE[j] * x[j]
                  if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                  out[j] = (v + 0.5) // 1
              end
              fout:write(spack(fmtH, tunpack(out, 1, cntH)))
              written = written + Hs

              for j = 1, cntH do
                  tail[j] = winE[cntH + j] * x[cntH + j]
              end
              prevPos = posIn
              k = k + 1
              if onProgress and k % 20 == 0 then onProgress(posIn * 100 / inFrames) end
          end
          if written <= 0 then error("The scale could not be changed for this audio") end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      pcall(function() if fm then fm:close() end end)
      pcall(function() File(monoPath).delete() end)
      if not ok then error(err, 0) end
  end

  local function tempoAudioToM4a(pfd, outPath, tempo, onProgress, durationMs, stamp)
      local pcm = tmpFile("tmp_" .. stamp .. ".pcm")
      local pcm2 = tmpFile("tmp2_" .. stamp .. ".pcm")
      local ok, err = pcall(function()
          local rate, ch = decodeAudioToPcm(pfd, pcm, function(p)
              if onProgress then onProgress(p * 0.2) end
          end, durationMs, false)
          wsolaStretchPcm(pcm, pcm2, ch, rate, 1 / tempo, function(p)
              if onProgress then onProgress(20 + p * 0.55) end
          end)
          encodePcmToM4a(pcm2, outPath, rate, ch, 128000, function(p)
              if onProgress then onProgress(75 + p * 0.24) end
          end)
      end)
      pcall(function() File(pcm).delete() end)
      pcall(function() File(pcm2).delete() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function volumePcmFile(inPath, outPath, ch, rate, mode, gainDb, fadeIn, fadeOut, onProgress)
      local floor = math.floor
      local fb = 2 * ch
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      local ok, err = pcall(function()
          local total = floor(fin:seek("end") / fb)
          fin:seek("set", 0)
          if total <= 0 then error("There is no audio to change") end
          local gain = 10 ^ (gainDb / 20)
          local base = 0
          if mode == 1 then
              -- Normalize: find the loudest sample, then scale it to about -1 dB
              base = 40
              local peak = 0
              local pos = 0
              while pos < total do
                  checkCancel()
                  local n = math.min(8192, total - pos)
                  local data = fin:read(n * fb)
                  if not data then break end
                  local got = floor(#data / fb)
                  if got <= 0 then break end
                  local vals = { string.unpack("<" .. string.rep("h", got * ch), data) }
                  for k = 1, got * ch do
                      local v = vals[k]
                      if v < 0 then v = -v end
                      if v > peak then peak = v end
                  end
                  pos = pos + got
                  if onProgress then onProgress(pos * 40 / total) end
              end
              if peak < 8 then error("This audio is silent, so it cannot be normalized") end
              gain = 29000 / peak
              if gain > 100 then gain = 100 end
              fin:seek("set", 0)
          end

          local fiF = floor(fadeIn * rate)
          local foF = floor(fadeOut * rate)
          local LTH = 30000
          local lgain = 1
          local LAT = 1 - math.exp(-1 / (0.0004 * rate))
          local LREL = 1 - math.exp(-1 / (0.1 * rate))
          local pos = 0
          while pos < total do
              checkCancel()
              local n = math.min(4096, total - pos)
              local data = fin:read(n * fb)
              if not data then break end
              local got = floor(#data / fb)
              if got <= 0 then break end
              local vals = { string.unpack("<" .. string.rep("h", got * ch), data) }
              local out = {}
              for f = 0, got - 1 do
                  local fi = pos + f
                  local fg = gain
                  if fiF > 0 and fi < fiF then
                      local t = fi / fiF
                      fg = fg * (t * t * (3 - 2 * t))
                  end
                  if foF > 0 and fi >= total - foF then
                      local t = (total - fi) / foF
                      if t < 0 then t = 0 end
                      fg = fg * (t * t * (3 - 2 * t))
                  end
                  local pk = 0
                  for c = 1, ch do
                      local v = vals[f * ch + c] * fg
                      if v < 0 then v = -v end
                      if v > pk then pk = v end
                  end
                  local tg = 1
                  if pk > LTH then tg = LTH / pk end
                  if tg < lgain then
                      lgain = lgain + (tg - lgain) * LAT
                  else
                      lgain = lgain + (tg - lgain) * LREL
                  end
                  local g2 = fg * lgain
                  for c = 1, ch do
                      local v = vals[f * ch + c] * g2
                      if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                      out[f * ch + c] = floor(v + 0.5)
                  end
              end
              local cnt = got * ch
              fout:write(string.pack("<" .. string.rep("h", cnt), table.unpack(out, 1, cnt)))
              pos = pos + got
              if onProgress then onProgress(base + pos * (100 - base) / total) end
          end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
  end

  local function volumeAudioToM4a(pfd, outPath, mode, gainDb, fadeIn, fadeOut, onProgress, durationMs, stamp)
      local pcm = tmpFile("vol_" .. stamp .. ".pcm")
      local pcm2 = tmpFile("vol2_" .. stamp .. ".pcm")
      local ok, err = pcall(function()
          local rate, ch = decodeAudioToPcm(pfd, pcm, function(p)
              if onProgress then onProgress(p * 0.25) end
          end, durationMs, false)
          volumePcmFile(pcm, pcm2, ch, rate, mode, gainDb, fadeIn, fadeOut, function(p)
              if onProgress then onProgress(25 + p * 0.45) end
          end)
          encodePcmToM4a(pcm2, outPath, rate, ch, 160000, function(p)
              if onProgress then onProgress(70 + p * 0.29) end
          end)
      end)
      pcall(function() File(pcm).delete() end)
      pcall(function() File(pcm2).delete() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function scaleAudioToM4a(pfd, outPath, semis, onProgress, durationMs, stamp)
      local pcm = tmpFile("scl_" .. stamp .. ".pcm")
      local pcm2 = tmpFile("scl2_" .. stamp .. ".pcm")
      local pcm3 = tmpFile("scl3_" .. stamp .. ".pcm")
      local ok, err = pcall(function()
          local rate, ch = decodeAudioToPcm(pfd, pcm, function(p)
              if onProgress then onProgress(p * 0.2) end
          end, durationMs, false)
          local r = 2 ^ (semis / 12)
          wsolaStretchPcm(pcm, pcm2, ch, rate, r, function(p)
              if onProgress then onProgress(20 + p * 0.5) end
          end)
          resamplePcmFile(pcm2, pcm3, ch, r, function(p)
              if onProgress then onProgress(70 + p * 0.1) end
          end)
          encodePcmToM4a(pcm3, outPath, rate, ch, 128000, function(p)
              if onProgress then onProgress(80 + p * 0.19) end
          end)
      end)
      pcall(function() File(pcm).delete() end)
      pcall(function() File(pcm2).delete() end)
      pcall(function() File(pcm3).delete() end)
      if not ok then
          pcall(function() File(outPath).delete() end)
          error(err, 0)
      end
  end

  local function silenceRemovePcm(inPath, outPath, rate, ch, thr, minMs, keepMs, onProgress)
      local floor = math.floor
      local winFrames = floor(rate / 100)
      if winFrames < 1 then winFrames = 1 end
      local fb = 2 * ch
      local winBytes = winFrames * fb
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      local removedWins, totalWins = 0, 0
      local ok, err = pcall(function()
          totalWins = floor(fin:seek("end") / winBytes)
          fin:seek("set", 0)
          if totalWins <= 0 then error("The audio is too short") end

          local n = winFrames * ch
          local fmt = "<" .. string.rep("h", n)
          local silent = {}
          for w = 1, totalWins do
              if w % 100 == 0 then
                  checkCancel()
                  if onProgress then onProgress(w * 50 / totalWins) end
              end
              local d = fin:read(winBytes)
              if not d or #d < winBytes then
                  totalWins = w - 1
                  break
              end
              local vals = { string.unpack(fmt, d) }
              local sum, cnt = 0, 0
              for k = 1, n, 4 do
                  local v = vals[k]
                  sum = sum + v * v
                  cnt = cnt + 1
              end
              silent[w] = (math.sqrt(sum / cnt) < thr)
          end

          local minWin = math.max(1, floor(minMs / 10))
          local keepWin = floor(keepMs / 10)
          local keep = {}
          for w = 1, totalWins do keep[w] = true end
          local w = 1
          while w <= totalWins do
              if silent[w] then
                  local e = w
                  while e + 1 <= totalWins and silent[e + 1] do e = e + 1 end
                  local len = e - w + 1
                  if len >= minWin and len > keepWin then
                      for k = w + keepWin, e do
                          keep[k] = false
                          removedWins = removedWins + 1
                      end
                  end
                  w = e + 1
              else
                  w = w + 1
              end
          end

          local w2 = 1
          while w2 <= totalWins do
              checkCancel()
              if keep[w2] then
                  local e = w2
                  while e + 1 <= totalWins and keep[e + 1] and (e + 1 - w2) < 1000 do e = e + 1 end
                  fin:seek("set", (w2 - 1) * winBytes)
                  local d = fin:read((e - w2 + 1) * winBytes)
                  if d then fout:write(d) end
                  w2 = e + 1
              else
                  w2 = w2 + 1
              end
              if onProgress and w2 % 100 == 0 then onProgress(50 + w2 * 50 / totalWins) end
          end
          fin:seek("set", totalWins * winBytes)
          local tail = fin:read("a")
          if tail and #tail > 0 and removedWins == 0 then fout:write(tail) end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
      local removedSec = removedWins * 0.01
      local newSec = (totalWins - removedWins) * 0.01
      if newSec <= 0 then error("Everything was detected as silence. Choose a lower sensitivity.") end
      return removedSec, newSec
  end

  local function reframeVideoOnly(pfd, tmpPath, ratioIdx, fillMode, onProgress, durationMs)
      local JArray = luajava.bindClass("java.lang.reflect.Array")
      local IntT = luajava.bindClass("java.lang.Integer").TYPE
      local FloatT = luajava.bindClass("java.lang.Float").TYPE
      local ClassC = luajava.bindClass("java.lang.Class")
      local EGL14 = luajava.bindClass("android.opengl.EGL14")
      local EGLExt = luajava.bindClass("android.opengl.EGLExt")
      local GLES20 = luajava.bindClass("android.opengl.GLES20")
      local GLES11Ext = luajava.bindClass("android.opengl.GLES11Ext")
      local STexture = luajava.bindClass("android.graphics.SurfaceTexture")
      local SurfaceC = luajava.bindClass("android.view.Surface")
      local OES = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
      local floor = math.floor

      local function mkIntArr(list)
          local a = JArray.newInstance(IntT, #list)
          for i, v in ipairs(list) do JArray.setInt(a, i - 1, v) end
          return a
      end

      local function mkFloatBuf(list)
          local bb = ByteBuffer.allocateDirect(#list * 4)
          bb.order(ByteOrder.nativeOrder())
          local fbuf = bb.asFloatBuffer()
          for _, v in ipairs(list) do fbuf.put(v) end
          fbuf.position(0)
          return fbuf
      end

      local function compile(kind, src)
          local sh = GLES20.glCreateShader(kind)
          GLES20.glShaderSource(sh, src)
          GLES20.glCompileShader(sh)
          local st = mkIntArr({ 0 })
          GLES20.glGetShaderiv(sh, GLES20.GL_COMPILE_STATUS, st, 0)
          if JArray.getInt(st, 0) == 0 then
              error("Shader compile failed: " .. tostring(GLES20.glGetShaderInfoLog(sh)))
          end
          return sh
      end

      local ex = MediaExtractor()
      local dec, enc, muxer, encSurface, stex, decSurface = nil, nil, nil, nil, nil, nil
      local dpy, eglCtx, eglSurf = nil, nil, nil
      local ok, err = pcall(function()
          ex.setDataSource(pfd.getFileDescriptor())
          local vIdx, vFmt = -1, nil
          for i = 0, ex.getTrackCount() - 1 do
              local f = ex.getTrackFormat(i)
              if tostring(f.getString("mime")):sub(1, 6) == "video/" then
                  vIdx = i
                  vFmt = f
                  break
              end
          end
          if vIdx < 0 then error("No video track found in this file") end
          ex.selectTrack(vIdx)
          local vmime = tostring(vFmt.getString("mime"))
          local w = vFmt.getInteger("width")
          local h = vFmt.getInteger("height")
          local rot = 0
          pcall(function() rot = vFmt.getInteger("rotation-degrees") end)
          local dispW, dispH = w, h
          if rot == 90 or rot == 270 then dispW, dispH = h, w end

          local fps = 30
          pcall(function() fps = vFmt.getInteger("frame-rate") end)
          pcall(function()
              local f = vFmt.getFloat("frame-rate")
              if f and f > 0 then fps = floor(f + 0.5) end
          end)
          if fps <= 0 then fps = 30 end
          if fps > 60 then fps = 60 end

          local big = { { 1080, 1920 }, { 1920, 1080 }, { 1080, 1080 }, { 1080, 1350 }, { 1440, 1080 }, { 1080, 1440 } }
          local small = { { 720, 1280 }, { 1280, 720 }, { 720, 720 }, { 720, 900 }, { 960, 720 }, { 720, 960 } }
          local srcLong = math.max(dispW, dispH)
          local pick = (srcLong >= 1900) and big or small
          local tw, th = pick[ratioIdx + 1][1], pick[ratioIdx + 1][2]

          local target = floor(tw * th * fps * 0.09)
          if target < 800000 then target = 800000 end
          if target > 16000000 then target = 16000000 end

          local ef = MediaFormat.createVideoFormat("video/avc", tw, th)
          ef.setInteger("color-format", 2130708361)
          ef.setInteger("bitrate", target)
          ef.setInteger("frame-rate", fps)
          ef.setInteger("i-frame-interval", 2)
          enc = MediaCodec.createEncoderByType("video/avc")
          enc.configure(ef, nil, nil, 1)
          encSurface = enc.createInputSurface()
          enc.start()

          -- EGL on the encoder surface
          dpy = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
          local ver = mkIntArr({ 0, 0 })
          if not EGL14.eglInitialize(dpy, ver, 0, ver, 1) then error("EGL could not start") end
          local cfgAttr = mkIntArr({
              EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
              EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
              EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE })
          local cfgs = JArray.newInstance(ClassC.forName("android.opengl.EGLConfig"), 1)
          local num = mkIntArr({ 0 })
          if not EGL14.eglChooseConfig(dpy, cfgAttr, 0, cfgs, 0, 1, num, 0) then error("EGL config was not found") end
          local cfg = JArray.get(cfgs, 0)
          eglCtx = EGL14.eglCreateContext(dpy, cfg, EGL14.EGL_NO_CONTEXT,
              mkIntArr({ EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE }), 0)
          eglSurf = EGL14.eglCreateWindowSurface(dpy, cfg, encSurface, mkIntArr({ EGL14.EGL_NONE }), 0)
          if not EGL14.eglMakeCurrent(dpy, eglSurf, eglSurf, eglCtx) then error("EGL could not be made current") end

          -- shaders
          local vs = compile(GLES20.GL_VERTEX_SHADER,
              "attribute vec2 aPosition;\nattribute vec2 aTexCoord;\nuniform mat4 uSTMatrix;\nvarying vec2 vTexCoord;\nvoid main() {\n  gl_Position = vec4(aPosition, 0.0, 1.0);\n  vTexCoord = (uSTMatrix * vec4(aTexCoord, 0.0, 1.0)).xy;\n}\n")
          local fs = compile(GLES20.GL_FRAGMENT_SHADER,
              "#extension GL_OES_EGL_image_external : require\nprecision mediump float;\nvarying vec2 vTexCoord;\nuniform samplerExternalOES sTexture;\nvoid main() {\n  gl_FragColor = texture2D(sTexture, vTexCoord);\n}\n")
          local prog = GLES20.glCreateProgram()
          GLES20.glAttachShader(prog, vs)
          GLES20.glAttachShader(prog, fs)
          GLES20.glLinkProgram(prog)
          local lst = mkIntArr({ 0 })
          GLES20.glGetProgramiv(prog, GLES20.GL_LINK_STATUS, lst, 0)
          if JArray.getInt(lst, 0) == 0 then error("The GL program could not be linked") end
          local posLoc = GLES20.glGetAttribLocation(prog, "aPosition")
          local tcLoc = GLES20.glGetAttribLocation(prog, "aTexCoord")
          local stLoc = GLES20.glGetUniformLocation(prog, "uSTMatrix")

          -- picture placement: fit (bars) or fill (crop)
          local scaleFit = math.min(tw / dispW, th / dispH)
          local scaleFill = math.max(tw / dispW, th / dispH)
          local sc = fillMode and scaleFill or scaleFit
          local sx = (dispW * sc) / tw
          local sy = (dispH * sc) / th
          local posBuf = mkFloatBuf({ -sx, -sy, sx, -sy, -sx, sy, sx, sy })
          local tcBuf = mkFloatBuf({ 0, 0, 1, 0, 0, 1, 1, 1 })

          -- texture + decoder
          local texArr = mkIntArr({ 0 })
          GLES20.glGenTextures(1, texArr, 0)
          local texId = JArray.getInt(texArr, 0)
          GLES20.glBindTexture(OES, texId)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
          GLES20.glTexParameteri(OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
          stex = STexture(texId)
          decSurface = SurfaceC(stex)
          local stm = JArray.newInstance(FloatT, 16)

          dec = MediaCodec.createDecoderByType(vmime)
          dec.configure(vFmt, decSurface, nil, 0)
          dec.start()

          muxer = MediaMuxer(tmpPath, 0)
          local info = MediaCodec.BufferInfo()
          local einfo = MediaCodec.BufferInfo()
          local inDone, decDone, encDone = false, false, false
          local started, track = false, -1
          local basePts, lastPts = nil, -1
          local wrote = false
          local lastTs = -1
          local durUs = (durationMs or 0) * 1000

          while not encDone do
              checkCancel()
              if not inDone then
                  local ii = dec.dequeueInputBuffer(1000)
                  if ii >= 0 then
                      local ib = dec.getInputBuffer(ii)
                      local n = ex.readSampleData(ib, 0)
                      if n < 0 then
                          dec.queueInputBuffer(ii, 0, 0, 0, 4)
                          inDone = true
                      else
                          dec.queueInputBuffer(ii, 0, n, ex.getSampleTime(), 0)
                          ex.advance()
                      end
                  end
              end

              if not decDone then
                  local oi = dec.dequeueOutputBuffer(info, 1000)
                  if oi >= 0 then
                      local rendered = info.size > 0
                      dec.releaseOutputBuffer(oi, rendered)
                      if rendered then
                          local got = false
                          for k = 1, 400 do
                              stex.updateTexImage()
                              local ts = stex.getTimestamp()
                              if ts ~= lastTs then
                                  lastTs = ts
                                  got = true
                                  break
                              end
                              Thread.sleep(3)
                          end
                          if got then
                              stex.getTransformMatrix(stm)
                              GLES20.glViewport(0, 0, tw, th)
                              GLES20.glClearColor(0.0, 0.0, 0.0, 1.0)
                              GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
                              GLES20.glUseProgram(prog)
                              GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
                              GLES20.glBindTexture(OES, texId)
                              GLES20.glUniformMatrix4fv(stLoc, 1, false, stm, 0)
                              GLES20.glEnableVertexAttribArray(posLoc)
                              GLES20.glVertexAttribPointer(posLoc, 2, GLES20.GL_FLOAT, false, 8, posBuf)
                              GLES20.glEnableVertexAttribArray(tcLoc)
                              GLES20.glVertexAttribPointer(tcLoc, 2, GLES20.GL_FLOAT, false, 8, tcBuf)
                              GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
                              EGLExt.eglPresentationTimeANDROID(dpy, eglSurf, info.presentationTimeUs * 1000)
                              EGL14.eglSwapBuffers(dpy, eglSurf)
                          end
                          if durUs > 0 and onProgress then onProgress(info.presentationTimeUs * 100 / durUs) end
                      end
                      if flagIs(info.flags, 4) then
                          decDone = true
                          enc.signalEndOfInputStream()
                      end
                  end
              end

              while true do
                  local eo = enc.dequeueOutputBuffer(einfo, decDone and 10000 or 1000)
                  if eo == -2 then
                      track = muxer.addTrack(enc.getOutputFormat())
                      muxer.start()
                      started = true
                  elseif eo >= 0 then
                      local ob = enc.getOutputBuffer(eo)
                      local isConfig = flagIs(einfo.flags, 2)
                      if started and (not isConfig) and einfo.size > 0 then
                          local pts = einfo.presentationTimeUs
                          if basePts == nil then
                              basePts = 0
                              if pts > 5000000 then basePts = pts end
                          end
                          local np = pts - basePts
                          if np <= lastPts then np = lastPts + 1 end
                          lastPts = np
                          einfo.presentationTimeUs = np
                          muxer.writeSampleData(track, ob, einfo)
                          wrote = true
                      end
                      enc.releaseOutputBuffer(eo, false)
                      if flagIs(einfo.flags, 4) then
                          encDone = true
                          break
                      end
                  else
                      break
                  end
              end
          end

          dec.stop()
          dec.release()
          dec = nil
          enc.stop()
          enc.release()
          enc = nil
          if wrote then muxer.stop() end
          muxer.release()
          muxer = nil
          if not wrote then error("The video could not be converted on this device") end
      end)

      pcall(function() if dec then dec.stop() end end)
      pcall(function() if dec then dec.release() end end)
      pcall(function() if enc then enc.stop() end end)
      pcall(function() if enc then enc.release() end end)
      pcall(function() if muxer then muxer.release() end end)
      pcall(function() if stex then stex.release() end end)
      pcall(function() if decSurface then decSurface.release() end end)
      pcall(function()
          if dpy then
              EGL14.eglMakeCurrent(dpy, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
              if eglSurf then EGL14.eglDestroySurface(dpy, eglSurf) end
              if eglCtx then EGL14.eglDestroyContext(dpy, eglCtx) end
              EGL14.eglReleaseThread()
          end
      end)
      pcall(function() if encSurface then encSurface.release() end end)
      pcall(function() ex.release() end)
      pcall(function() pfd.close() end)
      if not ok then
          pcall(function() File(tmpPath).delete() end)
          error(err, 0)
      end
  end

  local function deleteSegment(pfd, outPath, startUs, endUs)
      local extractor = MediaExtractor()
      extractor.setDataSource(pfd.getFileDescriptor())
      local muxer = newMuxer(outPath)
      local trackMap = {}
      local videoTrack = -1

      for i = 0, extractor.getTrackCount() - 1 do
          local format = extractor.getTrackFormat(i)
          local mime = tostring(format.getString(MediaFormat.KEY_MIME))
          if mime:find("video/") or mime:find("audio/") then
              trackMap[i] = muxer.addTrack(format)
              extractor.selectTrack(i)
              if mime:find("video/") and videoTrack == -1 then videoTrack = i end
          end
      end

      local joinUs = endUs
      local skipPart2 = false
      if videoTrack ~= -1 then
          local vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
          local vex = MediaExtractor()
          local ok = pcall(function()
              vex.setDataSource(vpfd.getFileDescriptor())
              vex.selectTrack(videoTrack)
              vex.seekTo(endUs, MediaExtractor.SEEK_TO_NEXT_SYNC)
              local t = vex.getSampleTime()
              if t >= 0 then
                  joinUs = t
              else
                  skipPart2 = true
              end
          end)
          pcall(function() vex.release() end)
          pcall(function() vpfd.close() end)
          if not ok then
              joinUs = endUs
              skipPart2 = false
          end
      end

      muxer.start()
      local buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
      local bufferInfo = MediaCodec.BufferInfo()
      local wrote = false

      if startUs > 0 then
          extractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
          while true do
              bufferInfo.size = extractor.readSampleData(buffer, 0)
              if bufferInfo.size < 0 then break end
              local pts = extractor.getSampleTime()
              if pts >= startUs + 1000000 then break end
              local tr = extractor.getSampleTrackIndex()
              if pts < startUs and trackMap[tr] then
                  bufferInfo.offset = 0
                  bufferInfo.presentationTimeUs = pts
                  bufferInfo.flags = extractor.getSampleFlags()
                  muxer.writeSampleData(trackMap[tr], buffer, bufferInfo)
                  wrote = true
              end
              extractor.advance()
          end
      end

      if not skipPart2 then
          extractor.seekTo(joinUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
          local shift = joinUs - startUs
          while true do
              bufferInfo.size = extractor.readSampleData(buffer, 0)
              if bufferInfo.size < 0 then break end
              local pts = extractor.getSampleTime()
              local tr = extractor.getSampleTrackIndex()
              if pts >= joinUs and trackMap[tr] then
                  local np = pts - shift
                  if np < 0 then np = 0 end
                  bufferInfo.offset = 0
                  bufferInfo.presentationTimeUs = np
                  bufferInfo.flags = extractor.getSampleFlags()
                  muxer.writeSampleData(trackMap[tr], buffer, bufferInfo)
                  wrote = true
              end
              extractor.advance()
          end
      end

      if wrote then
          muxer.stop()
      end
      muxer.release()
      extractor.release()
      pfd.close()
      if not wrote then error("Nothing is left after deleting this part") end
  end


    local lastPct = -1
    local function setProgress(p)
      p = math.floor(p)
      if p > 99 then p = 99 end
      if p < 0 then p = 0 end
      if p == lastPct then return end
      lastPct = p
      call("avProgress", p)
    end

              local success = false
              local outName = ""
              local errorMsg = ""
              local savedWhere = ""
              local outList = {}
              local opNote = ""

              local pcallSuccess, pcallErr = pcall(function()
                  local timestamp = SimpleDateFormat("HHmmss").format(Date())
                  local pfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")

                  if OP == 0 then
                      outName = "Extracted_" .. timestamp .. ".m4a"
                      copySingleTrack(pfd, getDownloadPath(outName), "audio/")

                  elseif OP == 3 then
                      outName = "Silent_" .. timestamp .. ".mp4"
                      copySingleTrack(pfd, getDownloadPath(outName), "video/")

                  elseif OP == 8 then
                      outName = "CompressedAudio_" .. timestamp .. ".m4a"
                      local brs = { 128000, 96000, 64000, 48000 }
                      compressAudioFile(pfd, getDownloadPath(outName), brs[compQ + 1] or 96000, setProgress, primary_file_duration)

                  elseif OP == 9 then
                      outName = "CompressedVideo_" .. timestamp .. ".mp4"
                      local outPath = getDownloadPath(outName)
                      local rotation = getRotation(primary_file_uri)
                      local tmpV = tmpFile("cmpv_" .. timestamp .. ".mp4")
                      local tmpA = tmpFile("cmpa_" .. timestamp .. ".m4a")

                      local aex = MediaExtractor()
                      aex.setDataSource(pfd.getFileDescriptor())
                      local aMime = nil
                      for i = 0, aex.getTrackCount() - 1 do
                          local m = tostring(aex.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "audio/" then
                              aMime = m
                              break
                          end
                      end
                      aex.release()
                      pfd.close()

                      local apfd = nil
                      local ok2, err2 = pcall(function()
                          local vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                          compressVideoOnly(vpfd, tmpV, compQ, function(p) setProgress(p * 0.85) end, primary_file_duration)

                          local audSetter = nil
                          if aMime == "audio/mp4a-latm" then
                              apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              audSetter = function(ex) ex.setDataSource(apfd.getFileDescriptor()) end
                          elseif aMime then
                              local tpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              compressAudioFile(tpfd, tmpA, 128000, function(p) setProgress(85 + p * 0.1) end, primary_file_duration)
                              audSetter = function(ex) ex.setDataSource(tmpA) end
                          end

                          setProgress(96)
                          muxVideoAudio(outPath, tmpV, audSetter, rotation)
                      end)
                      pcall(function() if apfd then apfd.close() end end)
                      pcall(function() File(tmpV).delete() end)
                      pcall(function() File(tmpA).delete() end)
                      if not ok2 then error(err2, 0) end

                  elseif OP == 10 then
                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV = false
                      for i = 0, ex0.getTrackCount() - 1 do
                          if tostring(ex0.getTrackFormat(i).getString("mime")):sub(1, 6) == "video/" then
                              hasV = true
                              break
                          end
                      end
                      ex0.release()

                      local wanted = {}
                      if splitMode == 0 then
                          if splitTimeMs <= 0 then error("Set the Split Time first") end
                          if primary_file_duration > 0 and splitTimeMs >= primary_file_duration then
                              error("The Split Time must be inside the file duration")
                          end
                          wanted[1] = splitTimeMs * 1000
                      else
                          local n = math.floor(splitParts or 0)
                          if n < 2 or n > 20 then error("Number of parts must be from 2 to 20") end
                          if primary_file_duration <= 0 then error("Could not read the duration of this file") end
                          for i = 1, n - 1 do
                              wanted[#wanted + 1] = math.floor(primary_file_duration * 1000 * i / n)
                          end
                      end
                      local ext = hasV and ".mp4" or ".m4a"
                      outName = "Split_" .. timestamp .. "_part1" .. ext
                      local paths = splitMedia(pfd, wanted, function(i)
                          return getDownloadPath("Split_" .. timestamp .. "_part" .. i .. ext)
                      end)
                      pfd.close()
                      for _, p in ipairs(paths) do
                          outList[#outList + 1] = tostring(File(p).getName())
                      end

                  elseif OP == 11 then
                      local factors = { 0.25, 0.5, 0.75, 1.25, 1.5, 2.0, 3.0, 4.0 }
                      local factor = factors[compQ + 1] or 1.0
                      if customSpeed then factor = customSpeed end
                      if factor < 0.25 or factor > 4 then
                          error("The speed must be a number from 0.25 to 4")
                      end
                      local removeAudio = (optQ == 1)

                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV, hasA = false, false
                      for i = 0, ex0.getTrackCount() - 1 do
                          local m = tostring(ex0.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "video/" then hasV = true end
                          if m:sub(1, 6) == "audio/" then hasA = true end
                      end
                      ex0.release()

                      if not hasV then
                          if not hasA then error("No audio or video track found in this file") end
                          outName = "SpeedChanged_" .. timestamp .. ".m4a"
                          speedAudioToM4a(pfd, getDownloadPath(outName), factor, setProgress, primary_file_duration, timestamp)
                      else
                          outName = "SpeedChanged_" .. timestamp .. ".mp4"
                          local outPath = getDownloadPath(outName)
                          local rotation = getRotation(primary_file_uri)
                          local tmpA = tmpFile("spda_" .. timestamp .. ".m4a")
                          pfd.close()
                          local vpfd = nil
                          local ok2, err2 = pcall(function()
                              local audSetter = nil
                              if hasA and not removeAudio then
                                  local apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                                  speedAudioToM4a(apfd, tmpA, factor, function(p) setProgress(p * 0.9) end, primary_file_duration, timestamp .. "v")
                                  audSetter = function(ex) ex.setDataSource(tmpA) end
                              end
                              setProgress(92)
                              vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              muxVideoAudio(outPath, function(ex) ex.setDataSource(vpfd.getFileDescriptor()) end,
                                  audSetter, rotation, 1 / factor)
                          end)
                          pcall(function() if vpfd then vpfd.close() end end)
                          pcall(function() File(tmpA).delete() end)
                          if not ok2 then
                              pcall(function() File(outPath).delete() end)
                              error(err2, 0)
                          end
                      end

                  elseif OP == 14 then
                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV = false
                      local aMime = nil
                      for i = 0, ex0.getTrackCount() - 1 do
                          local m = tostring(ex0.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "video/" then hasV = true end
                          if m:sub(1, 6) == "audio/" and not aMime then aMime = m end
                      end
                      ex0.release()
                      pfd.close()
                      if not hasV then error("This file has no video. Select a video file.") end

                      outName = "Ratio_" .. timestamp .. ".mp4"
                      local outPath = getDownloadPath(outName)
                      local tmpV = tmpFile("ratv_" .. timestamp .. ".mp4")
                      local tmpA = tmpFile("rata_" .. timestamp .. ".m4a")
                      local apfd = nil
                      local ok2, err2 = pcall(function()
                          local vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                          reframeVideoOnly(vpfd, tmpV, compQ, (optQ == 1), function(p) setProgress(p * 0.88) end, primary_file_duration)

                          local audSetter = nil
                          if aMime == "audio/mp4a-latm" then
                              apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              audSetter = function(ex) ex.setDataSource(apfd.getFileDescriptor()) end
                          elseif aMime then
                              local tpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              compressAudioFile(tpfd, tmpA, 128000, function(p) setProgress(88 + p * 0.07) end, primary_file_duration)
                              audSetter = function(ex) ex.setDataSource(tmpA) end
                          end
                          setProgress(96)
                          muxVideoAudio(outPath, tmpV, audSetter, 0)
                      end)
                      pcall(function() if apfd then apfd.close() end end)
                      pcall(function() File(tmpV).delete() end)
                      pcall(function() File(tmpA).delete() end)
                      if not ok2 then
                          pcall(function() File(outPath).delete() end)
                          error(err2, 0)
                      end

                  elseif OP == 15 then
                      local thrs = { 300, 700, 1500, 3000 }
                      local mins = { 100, 200, 300, 500, 1000, 2000 }
                      local keeps = { 0, 50, 100, 200, 300, 500 }
                      local thr = thrs[compQ + 1] or 700
                      local minMs = mins[optQ + 1] or 300
                      local keepMs = keeps[opt2Q + 1] or 100
                      if joinSecond and not secondary_file_uri then error("Select the second audio first") end

                      outName = "SilenceRemoved_" .. timestamp .. ".m4a"
                      local outPath = getDownloadPath(outName)
                      local pcmA = tmpFile("silA_" .. timestamp .. ".pcm")
                      local pcmB = tmpFile("silB_" .. timestamp .. ".pcm")
                      local pcmC = tmpFile("silC_" .. timestamp .. ".pcm")
                      local ok2, err2 = pcall(function()
                          local rate, ch = decodeAudioToPcm(pfd, pcmA, function(p) setProgress(p * 0.25) end, primary_file_duration, false)
                          if joinSecond then
                              local fd2 = ctx.getContentResolver().openFileDescriptor(secondary_file_uri, "r")
                              local r2, c2 = decodeAudioToPcm(fd2, pcmB, function(p) setProgress(25 + p * 0.08) end, getMediaDuration(secondary_file_uri), false)
                              appendPcm(pcmA, pcmB, r2, c2, rate, ch)
                          end
                          setProgress(34)
                          local removed, newLen = silenceRemovePcm(pcmA, pcmC, rate, ch, thr, minMs, keepMs,
                              function(p) setProgress(34 + p * 0.36) end)
                          setProgress(70)
                          encodePcmToM4a(pcmC, outPath, rate, ch, 128000, function(p) setProgress(70 + p * 0.29) end)
                          opNote = string.format("Removed %.1f seconds of silence. New length: %.1f seconds.", removed, newLen)
                      end)
                      pcall(function() File(pcmA).delete() end)
                      pcall(function() File(pcmB).delete() end)
                      pcall(function() File(pcmC).delete() end)
                      if not ok2 then
                          pcall(function() File(outPath).delete() end)
                          error(err2, 0)
                      end

                  elseif OP == 17 then
                      local semis
                      if compQ <= 11 then semis = compQ - 12 else semis = compQ - 11 end
                      if customScale then semis = customScale end
                      if semis < -12 or semis > 12 or semis == 0 then
                          error("The scale change must be from -12 to +12 semitones and not zero")
                      end
                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV, hasA = false, false
                      for i = 0, ex0.getTrackCount() - 1 do
                          local m = tostring(ex0.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "video/" then hasV = true end
                          if m:sub(1, 6) == "audio/" then hasA = true end
                      end
                      ex0.release()
                      if not hasA then error("No audio track found in this file") end

                      if not hasV then
                          outName = "ScaleChanged_" .. timestamp .. ".m4a"
                          scaleAudioToM4a(pfd, getDownloadPath(outName), semis, setProgress, primary_file_duration, timestamp)
                      else
                          outName = "ScaleChanged_" .. timestamp .. ".mp4"
                          local outPath = getDownloadPath(outName)
                          local rotation = getRotation(primary_file_uri)
                          local tmpA = tmpFile("scla_" .. timestamp .. ".m4a")
                          pfd.close()
                          local vpfd = nil
                          local ok2, err2 = pcall(function()
                              local apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              scaleAudioToM4a(apfd, tmpA, semis, function(p) setProgress(p * 0.92) end, primary_file_duration, timestamp .. "v")
                              setProgress(94)
                              vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              muxVideoAudio(outPath, function(ex) ex.setDataSource(vpfd.getFileDescriptor()) end,
                                  function(ex) ex.setDataSource(tmpA) end, rotation, 1)
                          end)
                          pcall(function() if vpfd then vpfd.close() end end)
                          pcall(function() File(tmpA).delete() end)
                          if not ok2 then
                              pcall(function() File(outPath).delete() end)
                              error(err2, 0)
                          end
                      end
                      opNote = string.format("The scale was changed by %+.2f semitones. The length stays the same.", semis)

                  elseif OP == 21 then
                      local tempos = { 0.5, 0.6, 0.7, 0.75, 0.8, 0.9, 1.1, 1.15, 1.25, 1.5, 1.75, 2.0 }
                      local tempo = tempos[compQ + 1] or 1.0
                      if customSpeed then tempo = customSpeed end
                      if tempo < 0.5 or tempo > 2 then
                          error("The tempo must be a number from 0.5 to 2")
                      end
                      local removeAudio = (optQ == 1)

                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV, hasA = false, false
                      for i = 0, ex0.getTrackCount() - 1 do
                          local m = tostring(ex0.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "video/" then hasV = true end
                          if m:sub(1, 6) == "audio/" then hasA = true end
                      end
                      ex0.release()

                      if not hasV then
                          if not hasA then error("No audio or video track found in this file") end
                          outName = "TempoChanged_" .. timestamp .. ".m4a"
                          tempoAudioToM4a(pfd, getDownloadPath(outName), tempo, setProgress, primary_file_duration, timestamp)
                      else
                          outName = "TempoChanged_" .. timestamp .. ".mp4"
                          local outPath = getDownloadPath(outName)
                          local rotation = getRotation(primary_file_uri)
                          local tmpA = tmpFile("tmpa_" .. timestamp .. ".m4a")
                          pfd.close()
                          local vpfd = nil
                          local ok2, err2 = pcall(function()
                              local audSetter = nil
                              if hasA and not removeAudio then
                                  local apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                                  tempoAudioToM4a(apfd, tmpA, tempo, function(p) setProgress(p * 0.9) end, primary_file_duration, timestamp .. "v")
                                  audSetter = function(ex) ex.setDataSource(tmpA) end
                              end
                              setProgress(92)
                              vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              muxVideoAudio(outPath, function(ex) ex.setDataSource(vpfd.getFileDescriptor()) end,
                                  audSetter, rotation, 1 / tempo)
                          end)
                          pcall(function() if vpfd then vpfd.close() end end)
                          pcall(function() File(tmpA).delete() end)
                          if not ok2 then
                              pcall(function() File(outPath).delete() end)
                              error(err2, 0)
                          end
                      end
                      opNote = string.format("The tempo was changed to %.2fx. The voice pitch stays the same.", tempo)

                  elseif OP == 22 then
                      local vmode = P.volMode or 0
                      local vdb = P.volDb or 0
                      local fadeIn = P.fadeIn or 0
                      local fadeOut = P.fadeOut or 0
                      if vmode == 0 and vdb == 0 and fadeIn == 0 and fadeOut == 0 then
                          error("Choose a volume change, Normalize, or a fade first")
                      end

                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV, hasA = false, false
                      for i = 0, ex0.getTrackCount() - 1 do
                          local m = tostring(ex0.getTrackFormat(i).getString("mime"))
                          if m:sub(1, 6) == "video/" then hasV = true end
                          if m:sub(1, 6) == "audio/" then hasA = true end
                      end
                      ex0.release()
                      if not hasA then error("No audio track found in this file") end

                      if not hasV then
                          outName = "Volume_" .. timestamp .. ".m4a"
                          volumeAudioToM4a(pfd, getDownloadPath(outName), vmode, vdb, fadeIn, fadeOut, setProgress, primary_file_duration, timestamp)
                      else
                          outName = "Volume_" .. timestamp .. ".mp4"
                          local outPath = getDownloadPath(outName)
                          local rotation = getRotation(primary_file_uri)
                          local tmpA = tmpFile("vola_" .. timestamp .. ".m4a")
                          pfd.close()
                          local vpfd = nil
                          local ok2, err2 = pcall(function()
                              local apfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              volumeAudioToM4a(apfd, tmpA, vmode, vdb, fadeIn, fadeOut, function(p) setProgress(p * 0.92) end, primary_file_duration, timestamp .. "v")
                              setProgress(94)
                              vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              muxVideoAudio(outPath, function(ex) ex.setDataSource(vpfd.getFileDescriptor()) end,
                                  function(ex) ex.setDataSource(tmpA) end, rotation, 1)
                          end)
                          pcall(function() if vpfd then vpfd.close() end end)
                          pcall(function() File(tmpA).delete() end)
                          if not ok2 then
                              pcall(function() File(outPath).delete() end)
                              error(err2, 0)
                          end
                      end
                      if vmode == 1 then
                          opNote = "The loudness was normalized. Loud peaks are protected so the sound does not crack."
                      else
                          opNote = string.format("The volume was changed by %+d dB.", vdb)
                      end

                  elseif OP == 23 then
                      local uris = {}
                      for _, it in ipairs(merge_list) do uris[#uris + 1] = it.uri end
                      pfd.close()
                      if #uris == 0 then error("No speech was created") end
                      outName = "TextToSpeech_" .. timestamp .. ".m4a"
                      local okT, errT = pcall(mergeAudioFiles, uris, getDownloadPath(outName), setProgress, timestamp)
                      for _, pth in ipairs(P.ttsFiles or {}) do
                          pcall(function() File(pth).delete() end)
                      end
                      if not okT then error(errT, 0) end

                  elseif OP == 12 then
                      outName = "ReverseAudio_" .. timestamp .. ".m4a"
                      compressAudioFile(pfd, getDownloadPath(outName), 128000, setProgress, primary_file_duration, { reverse = true })

                  elseif OP == 13 then
                      if not secondary_file_uri then error("Select the effect sound first") end
                      local ex0 = MediaExtractor()
                      ex0.setDataSource(pfd.getFileDescriptor())
                      local hasV = false
                      for i = 0, ex0.getTrackCount() - 1 do
                          if tostring(ex0.getTrackFormat(i).getString("mime")):sub(1, 6) == "video/" then
                              hasV = true
                              break
                          end
                      end
                      ex0.release()
                      pfd.close()

                      local startMs = fxStartMs or 0
                      local endMs = fxEndMs
                      local pause = (optQ == 1)
                      local vols = { 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.5, 2.0 }
                      local vol = vols[compQ + 1] or 1.0
                      local durMs = primary_file_duration
                      if durMs > 0 and startMs >= durMs then error("The effect start time must be inside the media duration") end
                      if endMs and endMs <= startMs then error("End time must be greater than the start time") end

                      outName = "FX_" .. timestamp .. (hasV and ".mp4" or ".m4a")
                      local outPath = getDownloadPath(outName)
                      local rotation = getRotation(primary_file_uri)
                      local mainPcm = tmpFile("fxmain_" .. timestamp .. ".pcm")
                      local fxPcm = tmpFile("fxsrc_" .. timestamp .. ".pcm")
                      local outPcm = tmpFile("fxout_" .. timestamp .. ".pcm")
                      local tmpA = tmpFile("fxaud_" .. timestamp .. ".m4a")

                      local ok2, err2 = pcall(function()
                          local mpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                          local rate, ch = decodeAudioToPcm(mpfd, mainPcm, function(p) setProgress(p * 0.30) end, durMs, hasV)
                          if not rate then
                              rate, ch = 44100, 2
                              writeSilentPcm(mainPcm, math.floor(durMs / 1000 * rate), ch)
                          end

                          local fpfd = ctx.getContentResolver().openFileDescriptor(secondary_file_uri, "r")
                          local rate2, ch2 = decodeAudioToPcm(fpfd, fxPcm, nil, 0, false)
                          setProgress(34)

                          local startFrame = math.floor(startMs * rate / 1000)
                          local fxLen = math.floor((File(fxPcm).length() / (2 * ch2)) * rate / rate2)
                          local lenFrames, loop = fxLen, false
                          if endMs then
                              lenFrames = math.floor((endMs - startMs) * rate / 1000)
                              loop = true
                          end
                          if lenFrames <= 0 then error("The effect is too short") end

                          local written = fxMixPcm(mainPcm, rate, ch, fxPcm, rate2, ch2, outPcm, startFrame, lenFrames,
                              vol, pause, loop, function(p) setProgress(34 + p * 0.2) end)
                          setProgress(55)

                          local audOut = hasV and tmpA or outPath
                          encodePcmToM4a(outPcm, audOut, rate, ch, 128000, function(p) setProgress(55 + p * 0.4) end)

                          if hasV then
                              setProgress(96)
                              local vpfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
                              local shiftUs = 0
                              if pause then shiftUs = math.floor(written * 1000000 / rate) end
                              local okm, errm = pcall(function()
                                  muxVideoAudio(outPath,
                                      function(ex) ex.setDataSource(vpfd.getFileDescriptor()) end,
                                      function(ex) ex.setDataSource(tmpA) end,
                                      rotation, 1, startMs * 1000, shiftUs)
                              end)
                              pcall(function() vpfd.close() end)
                              if not okm then error(errm, 0) end
                          end
                      end)
                      pcall(function() File(mainPcm).delete() end)
                      pcall(function() File(fxPcm).delete() end)
                      pcall(function() File(outPcm).delete() end)
                      pcall(function() File(tmpA).delete() end)
                      if not ok2 then
                          pcall(function() File(outPath).delete() end)
                          error(err2, 0)
                      end

                  elseif OP == 2 and P.trimMode == "delete" then
                      local ex = MediaExtractor()
                      ex.setDataSource(pfd.getFileDescriptor())
                      local hasVideo = false
                      for i = 0, ex.getTrackCount() - 1 do
                          if tostring(ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME)):find("video/") then
                              hasVideo = true
                              break
                          end
                      end
                      ex.release()
                      outName = "Deleted_" .. timestamp .. (hasVideo and ".mp4" or ".m4a")
                      local outPath = getDownloadPath(outName)

                      local startMs = P.startMs
                      local endMs = P.endMs
                      if endMs <= 0 then error("Set the End time to choose the part to delete") end
                      if endMs <= startMs then error("End time must be greater than start time") end
                      deleteSegment(pfd, outPath, startMs * 1000, endMs * 1000)

                  elseif OP == 1 or OP == 2 then
                      local extractor = MediaExtractor()
                      extractor.setDataSource(pfd.getFileDescriptor())

                      local hasVideo = false
                      for i = 0, extractor.getTrackCount() - 1 do
                          if tostring(extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME)):find("video/") then
                              hasVideo = true
                              break
                          end
                      end
                      local ext = hasVideo and ".mp4" or ".m4a"

                      if OP == 1 then
                          outName = "Cut_" .. timestamp .. ext
                      else
                          outName = "Trimmed_" .. timestamp .. ext
                      end
                      local outPath = getDownloadPath(outName)

                      local startMs = P.startMs
                      local endMs = P.endMs
                      if endMs <= startMs and endMs ~= 0 then error("End time must be greater than start time") end
                      if endMs == 0 then endMs = 999999999 * 1000 end

                      local startUs = startMs * 1000
                      local endUs = endMs * 1000

                      local muxer = newMuxer(outPath)
                      local trackMap = {}

                      for i = 0, extractor.getTrackCount() - 1 do
                          local format = extractor.getTrackFormat(i)
                          local mime = tostring(format.getString(MediaFormat.KEY_MIME))
                          if mime:find("video/") or mime:find("audio/") then
                              trackMap[i] = muxer.addTrack(format)
                              extractor.selectTrack(i)
                          end
                      end

                      muxer.start()
                      extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

                      local buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
                      local bufferInfo = MediaCodec.BufferInfo()
                      local firstPts = {}

                      while true do
                          bufferInfo.size = extractor.readSampleData(buffer, 0)
                          if bufferInfo.size < 0 then break end

                          local pts = extractor.getSampleTime()
                          if pts > endUs then break end

                          local currentTrack = extractor.getSampleTrackIndex()
                          if not firstPts[currentTrack] then
                              firstPts[currentTrack] = pts
                          end

                          bufferInfo.offset = 0
                          bufferInfo.presentationTimeUs = pts - firstPts[currentTrack]
                          if bufferInfo.presentationTimeUs < 0 then bufferInfo.presentationTimeUs = 0 end
                          bufferInfo.flags = extractor.getSampleFlags()

                          if trackMap[currentTrack] then
                              muxer.writeSampleData(trackMap[currentTrack], buffer, bufferInfo)
                          end
                          extractor.advance()
                      end
                      muxer.stop()
                      muxer.release()
                      extractor.release()
                      pfd.close()

                  elseif OP == 4 or OP == 18 then
                      if #merge_list == 0 then error("Add at least two files to the merge list first") end
                      local uris = { primary_file_uri }
                      for _, it in ipairs(merge_list) do uris[#uris + 1] = it.uri end
                      pfd.close()
                      if OP == 4 then
                          outName = "MergedAudio_" .. timestamp .. ".m4a"
                          mergeAudioFiles(uris, getDownloadPath(outName), setProgress, timestamp)
                      else
                          outName = "MergedVideo_" .. timestamp .. ".mp4"
                          local mvPath = getDownloadPath(outName)
                          mergeVideoAuto(uris, mvPath, setProgress, timestamp)
                          pcall(makeFastStart, mvPath)
                      end

                  elseif OP == 19 then
                      pfd.close()
                      outName = "AudioToVideo_" .. timestamp .. ".mp4"
                      local a2vPath = getDownloadPath(outName)
                      audioToVideoFile(primary_file_uri, P.picUris or {}, a2vPath, P, setProgress, timestamp)
                      pcall(makeFastStart, a2vPath)

                  elseif OP == 20 then
                      pfd.close()
                      local fmtIdx = P.v2aFmt or 0
                      outName = "VideoToAudio_" .. timestamp .. ((fmtIdx >= 3) and ".wav" or ".m4a")
                      videoToAudioFile(primary_file_uri, getDownloadPath(outName), fmtIdx, setProgress, timestamp, primary_file_duration)

                  elseif OP == 5 then
                      if not secondary_file_uri then error("Secondary media file required") end
                      outName = "AudioChanged_" .. timestamp .. ".mp4"
                      local outPath = getDownloadPath(outName)

                      local vidExtractor = MediaExtractor()
                      vidExtractor.setDataSource(pfd.getFileDescriptor())

                      local audPfd = ctx.getContentResolver().openFileDescriptor(secondary_file_uri, "r")
                      local audExtractor = MediaExtractor()
                      audExtractor.setDataSource(audPfd.getFileDescriptor())

                      local muxer = newMuxer(outPath)
                      local vidTrackOut = -1
                      local audTrackOut = -1

                      for i = 0, vidExtractor.getTrackCount() - 1 do
                          local format = vidExtractor.getTrackFormat(i)
                          if tostring(format.getString(MediaFormat.KEY_MIME)):find("video/") then
                              vidExtractor.selectTrack(i)
                              vidTrackOut = muxer.addTrack(format)
                              break
                          end
                      end

                      for i = 0, audExtractor.getTrackCount() - 1 do
                          local format = audExtractor.getTrackFormat(i)
                          if tostring(format.getString(MediaFormat.KEY_MIME)):find("audio/") then
                              audExtractor.selectTrack(i)
                              audTrackOut = muxer.addTrack(format)
                              break
                          end
                      end

                      if vidTrackOut == -1 or audTrackOut == -1 then error("Required tracks not found") end

                      muxer.start()
                      local buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
                      local bufferInfo = MediaCodec.BufferInfo()

                      local vidDone = false
                      local audDone = false

                      while not vidDone or not audDone do
                          local vidPts = -1
                          if not vidDone then
                              vidPts = vidExtractor.getSampleTime()
                              if vidPts < 0 then vidDone = true end
                          end

                          local audPts = -1
                          if not audDone then
                              audPts = audExtractor.getSampleTime()
                              if audPts < 0 then audDone = true end
                          end

                          if vidDone and audDone then break end

                          if not vidDone and (audDone or vidPts <= audPts) then
                              bufferInfo.size = vidExtractor.readSampleData(buffer, 0)
                              if bufferInfo.size >= 0 then
                                  bufferInfo.offset = 0
                                  bufferInfo.presentationTimeUs = vidPts
                                  bufferInfo.flags = vidExtractor.getSampleFlags()
                                  muxer.writeSampleData(vidTrackOut, buffer, bufferInfo)
                                  vidExtractor.advance()
                              else
                                  vidDone = true
                              end
                          elseif not audDone then
                              bufferInfo.size = audExtractor.readSampleData(buffer, 0)
                              if bufferInfo.size >= 0 then
                                  bufferInfo.offset = 0
                                  bufferInfo.presentationTimeUs = audPts
                                  bufferInfo.flags = audExtractor.getSampleFlags()
                                  muxer.writeSampleData(audTrackOut, buffer, bufferInfo)
                                  audExtractor.advance()
                              else
                                  audDone = true
                              end
                          end
                      end

                      muxer.stop()
                      muxer.release()
                      vidExtractor.release()
                      audExtractor.release()
                      pfd.close()
                      audPfd.close()
                  end
              end)

              if pcallSuccess then
                  success = true
                  local names = outList
                  if #names == 0 then names = { outName } end
                  local lines = {}
                  local outSize = 0
                  for idx, nm in ipairs(names) do
                      local src = getDownloadPath(nm)
                      if idx == 1 then
                          pcall(function() outSize = File(src).length() end)
                      end
                      local res, exErr = exportToDownloads(src, nm)
                      if res then
                          lines[#lines + 1] = res.where or nm
                          pcall(function() File(src).delete() end)
                      else
                          lines[#lines + 1] = src .. " (could not copy to Downloads: " .. tostring(exErr) .. ")"
                      end
                  end
                  savedWhere = table.concat(lines, "\n")
                  if opNote ~= "" then savedWhere = savedWhere .. "\n" .. opNote end
                  if (OP == 8 or OP == 9) and outSize > 0 and primary_file_size > 0 then
                      local pct = math.floor((1 - outSize / primary_file_size) * 100 + 0.5)
                      local note
                      if pct > 0 then
                          note = string.format("%d%% smaller", pct)
                      else
                          note = "not smaller - the file may already be well compressed, try a lower quality"
                      end
                      savedWhere = savedWhere .. string.format("\nSize: %.2f MB -> %.2f MB (%s)",
                          primary_file_size / 1048576, outSize / 1048576, note)
                  end
              else
                  errorMsg = tostring(pcallErr)
                  success = false
              end


    call("avDone", success, errorMsg, savedWhere)
  end

local TTS = {}
do
local ttsObj, ttsReady = nil, false
local ttsInitCbs = {}
local ttsActiveEngine = ""
local ttsSelectedEngine = "com.google.android.tts"
local ttsEngines = {}
local ttsLanguages = {}
local ttsVoiceRecords = {}
local ttsVoices = {}
TTS.saved = ""
local ttsCancel = false
local ttsDoneId = nil
local ttsHasListener = false
local ttsChunks, ttsFiles, ttsStamp, ttsFlag = {}, {}, "", ""

local function ttsEnsure(cb, engineName)
    if engineName ~= nil then ttsSelectedEngine = engineName end
    if ttsObj ~= nil and ttsActiveEngine ~= ttsSelectedEngine then
        pcall(function() ttsObj.stop() end)
        pcall(function() ttsObj.shutdown() end)
        ttsObj = nil
        ttsReady = false
    end
    if ttsObj ~= nil then
        if ttsReady then
            if cb then pcall(cb, true) end
        else
            ttsInitCbs[#ttsInitCbs + 1] = cb
        end
        return
    end
    ttsInitCbs[#ttsInitCbs + 1] = cb
    local okc = pcall(function()
        local listener = TextToSpeech.OnInitListener({
            onInit = function(status)
                ttsReady = (status == TextToSpeech.SUCCESS)
                local list = ttsInitCbs
                ttsInitCbs = {}
                for _, f in ipairs(list) do
                    if f then pcall(f, ttsReady) end
                end
            end
        })
        if ttsSelectedEngine ~= nil and ttsSelectedEngine ~= "" then
            ttsObj = TextToSpeech(ctx, listener, ttsSelectedEngine)
            ttsActiveEngine = ttsSelectedEngine
        else
            ttsObj = TextToSpeech(ctx, listener)
            ttsActiveEngine = ""
        end
    end)
    if not okc then
        ttsObj = nil
        ttsReady = false
        local list = ttsInitCbs
        ttsInitCbs = {}
        for _, f in ipairs(list) do
            if f then pcall(f, false) end
        end
    end
end

local ttsFillVoices

-- Android voice locales can contain region/variant tags. The language picker
-- must contain one entry per real language, not one entry per locale/voice.
local function ttsBaseLanguage(value)
    local code = tostring(value or ""):lower():gsub("_", "-")
    code = code:match("^([a-z][a-z][a-z]?)[%-].*$") or code
    if not code:match("^[a-z][a-z][a-z]?$") then
        code = code:match("^([a-z][a-z][a-z]?)") or ""
    end
    return code
end

local function ttsCollectCurrentEngine(engineName)
    local records, seen = {}, {}
    pcall(function()
        local set = ttsObj.getVoices()
        if set ~= nil then
            local it = set.iterator()
            while it.hasNext() do
                local voice = it.next()
                local installed = true
                pcall(function()
                    local features = voice.getFeatures()
                    if features ~= nil then
                        local hasNotInstalled = false
                        pcall(function() hasNotInstalled = features.contains("notInstalled") end)
                        if hasNotInstalled then installed = false end
                    end
                end)
                if installed then
                    local loc = voice.getLocale()
                    if loc ~= nil then
                        local lang = ttsBaseLanguage(loc.getLanguage())
                        local country = tostring(loc.getCountry() or ""):upper()
                        local name = tostring(voice.getName() or "")
                        if lang ~= "" and name ~= "" then
                            local localeTag = ""
                            pcall(function() localeTag = tostring(loc.toLanguageTag()) end)
                            if localeTag == "" then localeTag = lang .. (country ~= "" and ("-" .. country) or "") end
                            local key = (tostring(engineName) .. "|" .. localeTag .. "|" .. name):lower()
                            if not seen[key] then
                                seen[key] = true
                                local label = name
                                -- Some engines expose locale IDs instead of a human voice name.
                                if name:lower():match("^[a-z][a-z][a-z]?%-[0-9][0-9][0-9]$") then
                                    pcall(function()
                                        local display = tostring(loc.getDisplayName())
                                        if display ~= "" then label = display end
                                    end)
                                end
                                records[#records + 1] = {
                                    engine = engineName, name = name, label = label,
                                    lang = lang, country = country, locale = loc,
                                    key = key, localeTag = localeTag
                                }
                            end
                        end
                    end
                end
            end
        end
    end)
    return records
end

local function ttsPopulateLanguages()
    local byLang = {}
    for _, r in ipairs(ttsVoiceRecords) do
        if r.lang and r.lang ~= "" then byLang[r.lang] = true end
    end
    local langs = {}
    for code in pairs(byLang) do
        local name = code
        pcall(function() name = tostring(Locale(code).getDisplayLanguage()) end)
        if name == "" then name = code end
        langs[#langs + 1] = { code = code, name = name }
    end
    table.sort(langs, function(a, b)
        if a.code == "en" then return b.code ~= "en" end
        if b.code == "en" then return false end
        return a.name:lower() < b.name:lower()
    end)
    ttsLanguages = langs
    local items = ArrayList()
    local selected = 0
    for i, v in ipairs(langs) do
        items.add(v.name)
        if v.code == "en" then selected = i - 1 end
    end
    if #langs == 0 then items.add("No Google TTS voices installed") end
    if TTS.langSp then
        TTS.langSp.setAdapter(ArrayAdapter(ctx, android.R.layout.simple_spinner_dropdown_item, items))
        TTS.langSp.setSelection(selected)
    end
end

local function ttsFillLanguages()
    -- Use Google Text-to-Speech only; do not enumerate other installed engines.
    ttsVoiceRecords = {}
    local ok, found = pcall(function() return ttsCollectCurrentEngine("com.google.android.tts") end)
    if ok and found then ttsVoiceRecords = found end
    ttsPopulateLanguages()
end

local function ttsRefreshSelectedEngine()
    ttsFillLanguages()
end

local function ttsSplit(text)
    local maxLen = 3500
    pcall(function()
        local m = tonumber(TextToSpeech.getMaxSpeechInputLength())
        if m and m > 300 then maxLen = math.min(maxLen, m - 150) end
    end)
    text = text:gsub("\r", "")
    text = text:gsub("%.%s", ".\n")
    text = text:gsub("!%s", "!\n")
    text = text:gsub("%?%s", "?\n")
    text = text:gsub("۔%s*", "۔\n")
    text = text:gsub("؟%s*", "؟\n")
    local sentences = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local t = line:gsub("^%s+", ""):gsub("%s+$", "")
        if t ~= "" then
            while #t > maxLen do
                local cut = maxLen
                local sp = t:sub(1, maxLen):match("^.*()%s")
                if sp and sp > maxLen / 2 then cut = sp end
                sentences[#sentences + 1] = t:sub(1, cut)
                t = t:sub(cut + 1):gsub("^%s+", "")
            end
            if t ~= "" then sentences[#sentences + 1] = t end
        end
    end
    local chunks = {}
    local cur = ""
    for _, sn in ipairs(sentences) do
        if cur ~= "" and #cur + #sn + 1 > maxLen then
            chunks[#chunks + 1] = cur
            cur = sn
        else
            if cur == "" then cur = sn else cur = cur .. " " .. sn end
        end
    end
    if cur ~= "" then chunks[#chunks + 1] = cur end
    return chunks
end

local function avLaunch(opts)
    avWakeOn()
    avLastNotifPct = -1
    avNotify("Audio Video Editor", "Working... 0 percent", 0, true)
    local ok, err = pcall(function()
        thread(avWorker, ctx, avSerialize(opts))
    end)
    if not ok then avDone(false, tostring(err), "") end
end

local function ttsAbort(msg)
    for _, p in ipairs(ttsFiles) do
        pcall(function() File(p).delete() end)
    end
    ttsFiles = {}
    local pd = avPd
    avPd = nil
    pcall(function() if pd then pd.dismiss() end end)
    pcall(function() keepScreen(false) end)
    avNotifyCancel()
    if tostring(msg):find("Cancelled by user", 1, true) then
        Toast.makeText(ctx, "Cancelled", Toast.LENGTH_SHORT).show()
    else
        showError("Text to Speech", tostring(msg))
    end
end

local function ttsLaunchWorker()
    local uris = {}
    for _, p in ipairs(ttsFiles) do
        uris[#uris + 1] = tostring(Uri.fromFile(File(p)))
    end
    pcall(function() if avPd then avPd.setMessage("Saving the speech... Please wait.") end end)
    avLaunch({
        op = 23,
        primary = uris[1],
        duration = 0,
        size = 0,
        sdk = SDK,
        cancelFlag = ttsFlag,
        mergeUris = uris,
        ttsFiles = ttsFiles,
    })
end

local function ttsSynth(i)
    if ttsCancel then ttsAbort("Cancelled by user") return end
    if i > #ttsChunks then ttsLaunchWorker() return end
    pcall(function()
        if avPd then avPd.setMessage("Creating the voice... part " .. i .. " of " .. #ttsChunks) end
    end)
    local path = tostring(File(cacheRoot(), "tts_" .. ttsStamp .. "_" .. i .. ".wav").getAbsolutePath())
    pcall(function() File(path).delete() end)
    local id = "avtts_" .. ttsStamp .. "_" .. i
    ttsDoneId = nil
    local okS, r = pcall(function()
        return ttsObj.synthesizeToFile(ttsChunks[i], Bundle(), File(path), id)
    end)
    if not okS or r ~= 0 then
        ttsAbort("The voice could not be created. " .. tostring(r))
        return
    end
    local startT = os.time()
    local lastLen, stable = -1, 0
    local poll
    poll = function()
        if ttsCancel then ttsAbort("Cancelled by user") return end
        local len = 0
        pcall(function() len = File(path).length() end)
        -- Some Android TTS engines report the legacy completion callback
        -- before the synthesized file has been fully flushed. Always wait
        -- until the output file has stopped growing before merging it.
        local done = false
        if len > 256 and len == lastLen then
            stable = stable + 1
        else
            stable = 0
        end
        lastLen = len
        if stable >= 8 then done = true end
        if done then
            if len < 200 then
                ttsAbort("The voice produced no sound. Check that the selected language is installed in the phone settings.")
                return
            end
            ttsFiles[#ttsFiles + 1] = path
            ttsSynth(i + 1)
        elseif os.time() - startT > 300 then
            ttsAbort("The voice took too long to respond")
        else
            uiHandler.postDelayed(Runnable({ run = poll }), 400)
        end
    end
    uiHandler.postDelayed(Runnable({ run = poll }), 400)
end

local function ttsPrepareLanguage(langIdx, rateIdx, pitchIdx, callback)
    local selectedLanguage = ttsLanguages[langIdx + 1]
    if not selectedLanguage then
        callback(false, "No installed Google TTS language is available. Install a Google voice in Android Text-to-speech settings.")
        return
    end
    local okLocale, selectedLocale = pcall(function() return Locale(selectedLanguage.code) end)
    if not okLocale or selectedLocale == nil then
        callback(false, "The selected language is not available.")
        return
    end
    ttsEnsure(function(ready)
        if not ready then
            callback(false, "Google Text-to-Speech is not available. Please install or enable Google Speech Services.")
            return
        end
        local okSet, result = pcall(function() return ttsObj.setLanguage(selectedLocale) end)
        if not okSet or result == nil or result < 0 then
            callback(false, "Google TTS does not have an installed voice for this language. Please install it in Google Text-to-Speech settings.")
            return
        end
        local rates = { 0.5, 0.75, 1.0, 1.25, 1.5, 2.0 }
        local pitches = { 0.6, 0.8, 1.0, 1.2, 1.4 }
        local okRate, rateResult = pcall(function() return ttsObj.setSpeechRate(rates[rateIdx + 1] or 1.0) end)
        if not okRate or (rateResult ~= nil and rateResult < 0) then
            callback(false, "Could not apply the selected speaking speed.")
            return
        end
        local okPitch, pitchResult = pcall(function() return ttsObj.setPitch(pitches[pitchIdx + 1] or 1.0) end)
        if not okPitch or (pitchResult ~= nil and pitchResult < 0) then
            callback(false, "Could not apply the selected voice pitch.")
            return
        end
        callback(true)
    end, "com.google.android.tts")
end

local function ttsTestVoice()
    if avPd ~= nil then toast("Please wait. Another process is still running.") return end
    local langIdx, rateIdx, pitchIdx = 0, 2, 2
    pcall(function()
        if TTS.langSp then langIdx = TTS.langSp.getSelectedItemPosition() end
        if TTS.rateSp then rateIdx = TTS.rateSp.getSelectedItemPosition() end
        if TTS.pitchSp then pitchIdx = TTS.pitchSp.getSelectedItemPosition() end
    end)
    ttsPrepareLanguage(langIdx, rateIdx, pitchIdx, function(ready, err)
        if not ready then showError("Google Text-to-Speech", err) return end
        local sample = ""
        pcall(function() sample = tostring(TTS.textET.getText()) end)
        if sample:gsub("%s", "") == "" then
            local lang = ttsLanguages[langIdx + 1]
            local samples = {
                en = "Hello! This is a test of the selected Google text to speech voice.",
                ur = "السلام علیکم، یہ منتخب آواز کا ٹیسٹ ہے۔",
                ar = "السلام عليكم، هذا اختبار للصوت المحدد.",
            }
            sample = samples[lang and lang.code or ""] or "Test the selected voice by entering text above."
        end
        if #sample > 500 then sample = sample:sub(1, 500) end
        pcall(function()
            local params = Bundle()
            ttsObj.speak(sample, TextToSpeech.QUEUE_FLUSH, params, "av_tts_voice_test")
        end)
    end)
end

local function ttsStart()
    local text = ""
    pcall(function() text = tostring(TTS.textET.getText()) end)
    if text:gsub("%s", "") == "" then
        showError("Text to Speech", "Please type or paste the text first.")
        return
    end
    if avPd ~= nil then toast("Please wait. Another process is still running.") return end
    local langIdx, rateIdx, pitchIdx = 0, 2, 2
    pcall(function()
        if TTS.langSp then langIdx = TTS.langSp.getSelectedItemPosition() end
        if TTS.rateSp then rateIdx = TTS.rateSp.getSelectedItemPosition() end
        if TTS.pitchSp then pitchIdx = TTS.pitchSp.getSelectedItemPosition() end
    end)
    if not ttsLanguages[langIdx + 1] then
        showError("Text to Speech", "No installed Google TTS language is available. Please install a voice in Google Text-to-Speech settings.")
        return
    end
    ttsCancel = false
    ttsFiles = {}
    ttsStamp = os.date("%H%M%S")
    ttsFlag = tostring(File(cacheRoot(), "cancel.flag").getAbsolutePath())
    pcall(function() File(ttsFlag).delete() end)

    local pd = ProgressDialog(ctx)
    pd.setTitle("Google Text to Speech")
    pd.setMessage("Preparing the selected Google voice...")
    pd.setCancelable(false)
    pcall(function()
        pd.setButton(-2, "Cancel", DialogInterface.OnClickListener({
            onClick = function()
                ttsCancel = true
                pcall(function() File(ttsFlag).createNewFile() end)
                Toast.makeText(ctx, "Cancelling...", Toast.LENGTH_SHORT).show()
            end
        }))
    end)
    pcall(function() keepScreen(true) end)
    pd.show()
    avPd = pd

    ttsPrepareLanguage(langIdx, rateIdx, pitchIdx, function(ready, err)
        if not ready then ttsAbort(err) return end
        ttsChunks = ttsSplit(text)
        if #ttsChunks == 0 then ttsAbort("There is no text to read.") return end
        ttsSynth(1)
    end)
end

TTS.test = ttsTestVoice
TTS.start = ttsStart
TTS.ensure = ttsEnsure
TTS.fill = ttsFillLanguages
TTS.fillVoices = function() end
TTS.refreshEngine = ttsRefreshSelectedEngine
end

local function runOperation()
    if current_operation == 6 then safe(startJob)(false) return end
    if current_operation == 7 then toast("Use the Start Recording button") return end
    if current_operation == 23 then TTS.start() return end
    if not primary_file_uri then
        if current_operation == 4 or current_operation == 18 then
            showError("Audio Video Editor", "Add at least two files to the merge list first.")
            return
        end
        if current_operation == 19 then
            showError("Audio Video Editor", "Please select your audio file first, with the button at the top.")
            return
        end
        showError("Audio Video Editor", "Please select a primary media file first.")
        return
    end
    if current_operation == 19 and #picture_list == 0 then
        showError("Audio Video Editor", "Add at least one picture first.")
        return
    end
    if avPd ~= nil then
        toast("Please wait. Another process is still running.")
        return
    end

    stopVideoPreview()

    local flagPath = tostring(File(cacheRoot(), "cancel.flag").getAbsolutePath())
    pcall(function() File(flagPath).delete() end)

    local pd = ProgressDialog(ctx)
    pd.setTitle("Audio Video Editor")
    pd.setMessage("Processing media... Please wait.")
    pd.setCancelable(false)
    pcall(function()
        pd.setButton(-2, "Cancel", DialogInterface.OnClickListener({
            onClick = function()
                pcall(function() File(flagPath).createNewFile() end)
                Toast.makeText(ctx, "Cancelling...", Toast.LENGTH_SHORT).show()
            end
        }))
    end)
    pcall(function() keepScreen(true) end)
    pd.show()
    avPd = pd

    local compQ, optQ, opt2Q = 1, 0, 0
    local splitMode, splitParts, splitTimeMs = 0, 2, 0
    local fxStartMs, fxEndMs = 0, nil
    local customSpeed, customScale, joinSecond = nil, nil, false
    local startMs, endMs = 0, 0
    pcall(function()
        if compressSpinner then compQ = compressSpinner.getSelectedItemPosition() end
        if optSpinner then optQ = optSpinner.getSelectedItemPosition() end
        if optSpinner2 then opt2Q = optSpinner2.getSelectedItemPosition() end
        if splitModeSpinner then splitMode = splitModeSpinner.getSelectedItemPosition() end
        if splitPartsET then splitParts = tonumber(tostring(splitPartsET.getText())) or 0 end
        if (current_operation == 1 or current_operation == 2) and startTimeBtn and endTimeBtn then
            startMs = parseTimeMs(tostring(startTimeBtn.getText()))
            endMs = parseTimeMs(tostring(endTimeBtn.getText()))
        end
        if current_operation == 10 and startTimeBtn then
            splitTimeMs = parseTimeMs(tostring(startTimeBtn.getText()))
        end
        if current_operation == 15 and joinCB then joinSecond = joinCB.isChecked() end
        if (current_operation == 11 or current_operation == 21) and speedET then
            local t = tostring(speedET.getText()):gsub("%s", "")
            if t ~= "" then customSpeed = tonumber(t) or -1 end
        end
        if current_operation == 17 and scaleET then
            local t = tostring(scaleET.getText()):gsub("%s", "")
            if t ~= "" then customScale = tonumber(t) or -999 end
        end
        if current_operation == 13 then
            if startTimeBtn then fxStartMs = parseTimeMs(tostring(startTimeBtn.getText())) end
            if endTimeBtn then
                local et = tostring(endTimeBtn.getText())
                if not et:find("Not Set") then fxEndMs = parseTimeMs(et) end
            end
        end
    end)

    local mergeUris = {}
    for _, it in ipairs(merge_list) do mergeUris[#mergeUris + 1] = tostring(it.uri) end

    local opts = {
        op = current_operation,
        primary = tostring(primary_file_uri),
        duration = primary_file_duration or 0,
        size = primary_file_size or 0,
        sdk = SDK,
        cancelFlag = flagPath,
        trimMode = trim_mode,
        startMs = startMs,
        endMs = endMs,
        compQ = compQ,
        optQ = optQ,
        opt2Q = opt2Q,
        splitMode = splitMode,
        splitParts = splitParts,
        splitTimeMs = splitTimeMs,
        fxStartMs = fxStartMs,
        fxEndMs = fxEndMs,
        customSpeed = customSpeed,
        customScale = customScale,
        joinSecond = joinSecond,
        mergeUris = mergeUris,
    }
    if current_operation == 19 then
        opts.a2vTrans = a2vTransSp and a2vTransSp.getSelectedItemPosition() or 0
        opts.a2vMotion = a2vMotionSp and a2vMotionSp.getSelectedItemPosition() or 0
        opts.a2vTime = a2vTimeSp and a2vTimeSp.getSelectedItemPosition() or 0
        opts.a2vShape = a2vShapeSp and a2vShapeSp.getSelectedItemPosition() or 0
        opts.a2vFit = a2vFitSp and a2vFitSp.getSelectedItemPosition() or 0
        opts.a2vQuality = a2vQualitySp and a2vQualitySp.getSelectedItemPosition() or 0
        local pu = {}
        for _, it in ipairs(picture_list) do pu[#pu + 1] = tostring(it.uri) end
        opts.picUris = pu
    end
    if current_operation == 20 then
        opts.v2aFmt = v2aFmtSp and v2aFmtSp.getSelectedItemPosition() or 1
    end
    if current_operation == 22 then
        local dbs = { -12, -9, -6, -3, 3, 6, 9, 12, 15, 18 }
        local fades = { 0, 0.5, 1, 2, 3, 5, 8, 10 }
        opts.volMode = volModeSp and volModeSp.getSelectedItemPosition() or 0
        opts.volDb = dbs[(volAmtSp and volAmtSp.getSelectedItemPosition() or 5) + 1] or 6
        opts.fadeIn = fades[(fadeInSp and fadeInSp.getSelectedItemPosition() or 0) + 1] or 0
        opts.fadeOut = fades[(fadeOutSp and fadeOutSp.getSelectedItemPosition() or 0) + 1] or 0
        if opts.volMode == 1 then opts.volDb = 0 end
    end
    if secondary_file_uri then opts.secondary = tostring(secondary_file_uri) end

    avWakeOn()
    avLastNotifPct = -1
    avNotify("Audio Video Editor", "Working... 0 percent", 0, true)

    local ok, err = pcall(function()
        thread(avWorker, ctx, avSerialize(opts))
    end)
    if not ok then avDone(false, tostring(err), "") end
end

local function executeOperation()
    if current_operation == 16 then
        if voApply then voApply() end
        return
    end
    if current_operation == 2 and primary_file_uri then
        local dlg = AlertDialog.Builder(ctx)
        dlg.setTitle("Trim")
        dlg.setMessage("What do you want to do with the selected time range?\n\nTRIM: keep only the selected part.\n\nDELETE PART: remove the selected part and join the part before and after it.")
        dlg.setPositiveButton("TRIM", function()
            trim_mode = "keep"
            runOperation()
        end)
        dlg.setNegativeButton("DELETE PART", function()
            trim_mode = "delete"
            runOperation()
        end)
        dlg.setNeutralButton("CANCEL", nil)
        dlg.show()
    else
        trim_mode = "keep"
        runOperation()
    end
end

local function playFull()
    if not primary_file_uri then
        Toast.makeText(ctx, "Select a media file first", Toast.LENGTH_SHORT).show()
        return
    end

    if active_preview_mode == 3 and videoPreviewPlayer then
        if is_playing then
            pcall(function() videoPreviewPlayer.pause() end)
            is_playing = false
            if playFullBtn then setT(playFullBtn, "RESUME") end
        else
            pcall(function() videoPreviewPlayer.start() end)
            is_playing = true
            if playFullBtn then setT(playFullBtn, "PAUSE") end
            if posRunnable then uiHandler.postDelayed(posRunnable, 200) end
        end
        return
    end

    stopVideoPreview()
    active_preview_mode = 3
    is_video_previewing = true
    videoPreviewPlayer = MediaPlayer()

    posRunnable = Runnable{
        run = function()
            if active_preview_mode == 3 and is_playing and videoPreviewPlayer then
                pcall(function()
                    setT(posTV, "Current position: " .. formatTimeMs(videoPreviewPlayer.getCurrentPosition()))
                end)
                uiHandler.postDelayed(posRunnable, 200)
            end
        end
    }

    local success, err = pcall(function()
        local pfd = ctx.getContentResolver().openFileDescriptor(primary_file_uri, "r")
        videoPreviewPlayer.setDataSource(pfd.getFileDescriptor())
        pfd.close()

        videoPreviewPlayer.setOnPreparedListener(MediaPlayer.OnPreparedListener{
            onPrepared = function(mp)
                mp.start()
                is_playing = true
                if playFullBtn then setT(playFullBtn, "PAUSE") end
                uiHandler.postDelayed(posRunnable, 200)
            end
        })

        videoPreviewPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{
            onCompletion = function(mp)
                stopVideoPreview()
            end
        })
        videoPreviewPlayer.prepareAsync()
    end)

    if not success then
        stopVideoPreview()
        showError("Playback Error", tostring(err))
    end
end

local function setFromCurrent(isStart)
    local pos = nil
    if is_video_previewing and videoPreviewPlayer then
        pcall(function() pos = videoPreviewPlayer.getCurrentPosition() end)
    end
    if pos == nil then
        Toast.makeText(ctx, "Play the media first, then tap this button at the point you want", Toast.LENGTH_LONG).show()
        return
    end
    local t = formatTimeMs(pos)
    if isStart and startTimeBtn then
        startTimeBtn.setText(startPrefix .. t)
        Toast.makeText(ctx, "Start time set to " .. t, Toast.LENGTH_SHORT).show()
    elseif not isStart and endTimeBtn then
        endTimeBtn.setText("End Time: " .. t)
        Toast.makeText(ctx, "End time set to " .. t, Toast.LENGTH_SHORT).show()
    end
end

local opHistory = {}
local opSpinner = nil
local navigatingBack = false

local opMap = { 16, 0, 20, 19, 2, 3, 4, 18, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 21, 22, 23 }

local function posOfOp(op)
    for i, v in ipairs(opMap) do
        if v == op then return i - 1 end
    end
    return 0
end

local function goBack()
    if voOnResult then
        if voShowMain then voShowMain() end
        return
    end
    local target = table.remove(opHistory)
    if target ~= nil and opSpinner then
        if target ~= current_operation then
            navigatingBack = true
            stopVideoPreview()
            opSpinner.setSelection(posOfOp(target))
        end
    else
        pcall(stopVideoPreview)
        activity.finish()
    end
end

function onKeyDown(code, event)
    if code == 4 then
        local ok = pcall(goBack)
        if not ok then activity.finish() end
        return true
    end
    return false
end

function voOnFilePicked(uri, name)
  voPendingUri = uri
  voPendingName = name
  if current_operation == 16 and voApplyPending then
    pcall(voApplyPending)
  end
end

local function voGetRoot()
  if voRoot then return voRoot end
    local OUT_DIR = tostring(File(getDownloadPath("voice_over.tmp")).getParent())
  local PREVIEW_SECONDS = 30
  local PREVIEW_FILE = activity.getCacheDir().getAbsolutePath() .. "/echo_preview.wav"
  local TMP_PCM = activity.getCacheDir().getAbsolutePath() .. "/echo_tmp.pcm"

  -- Delay: 50, 100, 150 ... 1000 ms in steps of 50, then 1250, 1500, 1750, 2000 ms
  local DELAYS = {}
  for v = 50, 1000, 50 do DELAYS[#DELAYS + 1] = v end
  for _, v in ipairs({ 1250, 1500, 1750, 2000 }) do DELAYS[#DELAYS + 1] = v end
  -- Echo Volume: 5, 10, 15 ... 90 percent in steps of 5
  local VOLUMES = {}
  for v = 5, 90, 5 do VOLUMES[#VOLUMES + 1] = v end

  local function idxOf(list, value)
    for i, v in ipairs(list) do
      if v == value then return i - 1 end
    end
    return 0
  end
  local REV_LEVELS = { 0, 10, 20, 30, 40, 50, 60, 70, 80 }                  -- percent, 0 = Off
  -- Reverb Volume: 50, 55, 60 ... 200 percent in steps of 5 (final loudness of the reverb)
  local REV_VOLUMES = {}
  for v = 50, 200, 5 do REV_VOLUMES[#REV_VOLUMES + 1] = v end
  local ROOM_NAMES = { "Small Room", "Medium Room", "Large Room", "Hall", "Masjid Hall" }
  local REV_TYPE_NAMES = { "Normal", "Underwater (Water)", "Cave", "Bright Small Room", "Metal Tank",
                           "Vocal Plate, smooth and shiny", "Studio Vocal, short and clean", "Warm Hall, soft and rich",
                           "Cathedral, grand and long", "Dreamy, floating and wide" }
  local REV_TYPE_TAGS = { "", "Underwater", "Cave", "BrightRoom", "MetalTank", "VocalPlate", "StudioVocal", "WarmHall", "Cathedral", "Dreamy" }

  -- Recording modes: the microphone sources tried in order (1 = standard, 9 = unprocessed, 6 = voice recognition)
  local REC_MODE_NAMES = { "Standard microphone, balanced, recommended",
                           "Clean, no processing, best for naat, tilawat and songs",
                           "Speech, reduces background noise" }
  local REC_SOURCES = { { 1 }, { 9, 6, 1 }, { 6, 1 } }
  local MOVE_NAMES = { "Off", "Smooth, left and right", "8D, circling around you", "Jump, left then right" }
  local MOVE_TAGS = { "", "Smooth", "8D", "Jump" }
  local MOVE_WHAT = { "", "smooth left and right movement", "8D circling movement", "jumping left and right movement" }
  local MOVE_SPEEDS = { 20, 15, 10, 8, 6, 5, 4, 3, 2, 1.5, 1 }          -- seconds for one full round
  local MOVE_WIDTHS = { 20, 40, 60, 80, 100 }                           -- percent
  local REV_DELAYS = { -1, 0, 10, 20, 30, 50, 75, 100, 150, 200, 300 }   -- ms before the reverb starts, -1 = Auto from room size

  -- true  = a mono recording is saved as stereo, so echo and reverb sound wide and rich
  -- false = keep the same number of channels as the original file
  local UPMIX_MONO = true

  -- Save formats. kbps 0 = WAV (lossless, big). M4A = AAC, much smaller (about 1 MB per minute at 128 kbps).
  local FORMAT_NAMES = { "WAV lossless, largest file", "M4A 192 kbps, best quality", "M4A 128 kbps, recommended", "M4A 64 kbps, smallest file" }
  local FORMAT_KBPS = { 0, 192, 128, 64 }

  -- Voice Enhancer presets (bass, warmth, clarity, treble, compression, de-esser).
  -- The enhancer works on the dry voice first, then echo and reverb are added on top,
  -- so the echo and the reverb carry the improved sound too.
  local TONE_NAMES = {
    "Off",
    "Bass Boost",
    "Deep Voice",
    "Warm Voice",
    "Clear Voice",
    "Treble Boost",
    "Naat and Tilawat Polish",
    "Song Vocal",
    "Radio Voice",
    "Loudspeaker",
    "Scale Change (change the key)",
  }
  local TONE_WHAT = { "", "bass boost", "deep voice", "warm voice", "clear voice", "treble boost", "voice polish", "song vocal enhancer", "radio voice", "loudspeaker", "scale change" }
  -- Noise Reducer levels: how hard the noise is pushed down (mu) and the lowest gain (beta)
  local NOISE_NAMES = { "Off", "Low", "Medium", "High", "Very High" }
  local NOISE_TAGS = { "", "Low", "Medium", "High", "VeryHigh" }
  local NOISE_MU = { 1.0, 1.8, 2.8, 4.0 }
  local NOISE_BETA = { 0.35, 0.20, 0.12, 0.07 }

  -- Voice Changer presets: p = pitch in semitones, f = voice size (formants) in semitones,
  -- mono = flat robot pitch in Hz, vibD / vibHz = wobble depth in semitones and speed
  local VC_NAMES = { "Off", "Man to Woman", "Woman to Man", "Child", "Deep Voice", "Old Man", "Giant", "Chipmunk", "Robot", "Alien" }
  local VC_TAGS = { "", "ManToWoman", "WomanToMan", "Child", "DeepVoice", "OldMan", "Giant", "Chipmunk", "Robot", "Alien" }
  local VC_PARAMS = {
    {},
    { p = 7, f = 2.5 },
    { p = -7, f = -2.5 },
    { p = 9, f = 4 },
    { p = -5, f = -3 },
    { p = -2, f = -1.5, vibD = 0.35, vibHz = 5 },
    { p = -10, f = -6 },
    { p = 12, f = 7 },
    { mono = 110 },
    { p = 4, f = 3, vibD = 1.6, vibHz = 7 },
  }
  local VC_AMT_NAMES = { "Light, 60 percent", "Normal, 100 percent", "Strong, 140 percent" }
  local VC_AMT = { 0.6, 1.0, 1.4 }

  local TONE_TAG = { "", "BassBoost", "DeepVoice", "WarmVoice", "ClearVoice", "TrebleBoost", "Polish", "SongVocal", "RadioVoice", "Loudspeaker", "ScaleChange" }

  -- The "Enhancer Amount" dropdown shows different options for each enhancer.
  -- Bass Boost and Treble Boost are chosen in dB; the others use a strength level.
  local LEVEL_NAMES = { "Very light, 40 percent", "Light, 70 percent", "Medium, 100 percent, default", "Strong, 135 percent", "Very strong, 170 percent" }
  local LEVEL_VALUES = { 0.4, 0.7, 1.0, 1.35, 1.7 }
  -- Radio Voice and Loudspeaker go up to 200 percent
  local STRONG_NAMES = { "Very light, 40 percent", "Light, 70 percent", "Medium, 100 percent, default", "Strong, 135 percent", "Very strong, 170 percent", "Maximum, 200 percent" }
  local STRONG_VALUES = { 0.4, 0.7, 1.0, 1.35, 1.7, 2.0 }
  local TONE_LEVELS = {
    [2] = { label = "Bass Boost Amount",
            names = { "Very light, plus 3 dB", "Light, plus 5 dB", "Medium, plus 7 dB, default", "Strong, plus 9 dB", "Very strong, plus 12 dB" },
            values = { 3, 5, 7, 9, 12 }, def = 3 },
    [3] = { label = "Deep Voice Depth", names = LEVEL_NAMES, values = LEVEL_VALUES, def = 3 },
    [4] = { label = "Warm Voice Warmth", names = LEVEL_NAMES, values = LEVEL_VALUES, def = 3 },
    [5] = { label = "Clear Voice Clarity", names = LEVEL_NAMES, values = LEVEL_VALUES, def = 3 },
    [6] = { label = "Treble Boost Amount",
            names = { "Very light, plus 2 dB", "Light, plus 4 dB", "Medium, plus 6 dB, default", "Strong, plus 8 dB", "Very strong, plus 10 dB" },
            values = { 2, 4, 6, 8, 10 }, def = 3 },
    [7] = { label = "Naat and Tilawat Polish Strength", names = LEVEL_NAMES, values = LEVEL_VALUES, def = 3 },
    [8] = { label = "Song Vocal Strength", names = LEVEL_NAMES, values = LEVEL_VALUES, def = 3 },
    [9] = { label = "Radio Voice Strength", names = STRONG_NAMES, values = STRONG_VALUES, def = 3 },
    [10] = { label = "Loudspeaker Strength", names = STRONG_NAMES, values = STRONG_VALUES, def = 3 },
  }

  -- Scale Change: move the key up or down in semitones without changing the speed
  local SCALE_NAMES, SCALE_VALUES = {}, {}
  do
    local notes = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
    for v = -12, -1 do
      local n = -v
      SCALE_NAMES[#SCALE_NAMES + 1] = string.format("Down %d semitone%s (%d, for example C to %s)", n, n == 1 and "" or "s", v, notes[((12 - n) % 12) + 1])
      SCALE_VALUES[#SCALE_VALUES + 1] = v
    end
    for v = 1, 12 do
      SCALE_NAMES[#SCALE_NAMES + 1] = string.format("Up %d semitone%s (+%d, for example C to %s)", v, v == 1 and "" or "s", v, notes[(v % 12) + 1])
      SCALE_VALUES[#SCALE_VALUES + 1] = v
    end
  end
  TONE_LEVELS[11] = { label = "Scale Shift", names = SCALE_NAMES, values = SCALE_VALUES, def = 14 }

  local selectedPath = nil
  local selectedName = nil
  local selPlayer = nil
  local resPlayer = nil
  local resultPath = nil
  local player = nil
  local lastError = ""
  local recorder, recording, recPath, recStart = nil, false, nil, 0

  local root = LinearLayout(activity)
  root.setOrientation(1)
  root.setPadding(8, 8, 8, 8)

  local function label(text)
    local t = TextView(activity)
    t.setText(text)
    t.setTextSize(18)
    t.setPadding(0, 24, 0, 8)
    root.addView(t)
    return t
  end

  local function makeSpinner(items, defaultIndex, desc)
    local ad = ArrayAdapter(activity, android.R.layout.simple_spinner_item)
    for i = 1, #items do ad.add(items[i]) end
    ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    local sp = Spinner(activity)
    sp.setAdapter(ad)
    sp.setSelection(defaultIndex)
    sp.setContentDescription(desc)
    root.addView(sp)
    return sp
  end

  -- replace the options of an existing dropdown
  local function setSpinnerItems(sp, items, defaultIndex)
    local ad = ArrayAdapter(activity, android.R.layout.simple_spinner_item)
    for i = 1, #items do ad.add(items[i]) end
    ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    sp.setAdapter(ad)
    sp.setSelection(defaultIndex)
  end

  local function makeButton(text)
    local b = Button(activity)
    b.setText(text)
    root.addView(b)
    return b
  end


  local heading = label("Voice Over: Noise Reducer, Voice Changer, Voice Enhancer, Sound Movement, Echo and Reverb")

  local fileText = label("Selected file: none")
  local selectBtn = makeButton("Select Audio File")
  local recModeLabel = label("Recording Mode")
  local recModeSpinner = makeSpinner(REC_MODE_NAMES, 0, "Recording Mode")
  local recBtn = makeButton("Start Recording")
  local playBtn = makeButton("Play")
  local delBtn = makeButton("Delete Recording")
  playBtn.setVisibility(8)
  delBtn.setVisibility(8)

  local moveLabel = label("Sound Movement")
  local moveSpinner = makeSpinner(MOVE_NAMES, 0, "Sound Movement")
  local moveSpeedLabel = label("Movement Speed")
  local moveSpeedItems = {}
  for i, v in ipairs(MOVE_SPEEDS) do moveSpeedItems[i] = v .. " seconds for one round" end
  local moveSpeedSpinner = makeSpinner(moveSpeedItems, idxOf(MOVE_SPEEDS, 6), "Movement Speed")
  local moveWidthLabel = label("Movement Width")
  local moveWidthItems = {}
  for i, v in ipairs(MOVE_WIDTHS) do moveWidthItems[i] = v .. " percent" end
  local moveWidthSpinner = makeSpinner(moveWidthItems, idxOf(MOVE_WIDTHS, 100), "Movement Width")
  moveSpeedLabel.setVisibility(8)
  moveSpeedSpinner.setVisibility(8)
  moveWidthLabel.setVisibility(8)
  moveWidthSpinner.setVisibility(8)

  label("Voice Enhancer")
  local toneSpinner = makeSpinner(TONE_NAMES, 0, "Voice Enhancer")

  local toneAmtLabel = label("Enhancer Amount")
  local toneAmtSpinner = makeSpinner({ "Not needed, Voice Enhancer is off" }, 0, "Enhancer Amount")
  toneAmtSpinner.setEnabled(false)
  toneAmtLabel.setVisibility(8)     -- hidden while Voice Enhancer is Off
  toneAmtSpinner.setVisibility(8)

  label("Noise Reducer")
  local noiseSpinner = makeSpinner(NOISE_NAMES, 0, "Noise Reducer")

  label("Voice Changer")
  local vcSpinner = makeSpinner(VC_NAMES, 0, "Voice Changer")
  local vcAmtLabel = label("Voice Changer Amount")
  local vcAmtSpinner = makeSpinner(VC_AMT_NAMES, 1, "Voice Changer Amount")
  vcAmtLabel.setVisibility(8)       -- hidden while Voice Changer is Off
  vcAmtSpinner.setVisibility(8)

  label("Echo Count")
  local countItems = {}
  countItems[1] = "Off"
  for i = 1, 15 do countItems[i + 1] = tostring(i) end
  local countSpinner = makeSpinner(countItems, 0, "Echo Count")

  local delayLabel = label("Delay")
  local delayItems = {}
  for i, v in ipairs(DELAYS) do delayItems[i] = v .. " ms" end
  local delaySpinner = makeSpinner(delayItems, idxOf(DELAYS, 500), "Delay")

  local volLabel = label("Volume")
  local volItems = {}
  for i, v in ipairs(VOLUMES) do volItems[i] = v .. " percent" end
  local volSpinner = makeSpinner(volItems, idxOf(VOLUMES, 50), "Echo Volume")

  label("Reverb Level")
  local revItems = {}
  for i, v in ipairs(REV_LEVELS) do
    if v == 0 then revItems[i] = "Off" else revItems[i] = v .. " percent" end
  end
  local revSpinner = makeSpinner(revItems, 0, "Reverb Level")

  local roomLabel = label("Reverb Room Size")
  local roomSpinner = makeSpinner(ROOM_NAMES, 1, "Reverb Room Size")

  local revTypeLabel = label("Reverb Type")
  local revTypeSpinner = makeSpinner(REV_TYPE_NAMES, 0, "Reverb Type")

  local revDelayLabel = label("Reverb Delay")
  local revDelayItems = {}
  for i, v in ipairs(REV_DELAYS) do
    if v < 0 then revDelayItems[i] = "Auto, from room size" else revDelayItems[i] = v .. " ms" end
  end
  local revDelaySpinner = makeSpinner(revDelayItems, 0, "Reverb Delay")

  local revVolLabel = label("Reverb Volume")
  local revVolItems = {}
  for i, v in ipairs(REV_VOLUMES) do revVolItems[i] = v .. " percent" end
  local revVolSpinner = makeSpinner(revVolItems, idxOf(REV_VOLUMES, 100), "Reverb Volume")

  -- Echo and Reverb options stay hidden while Echo Count / Reverb Level are Off
  delayLabel.setVisibility(8)
  delaySpinner.setVisibility(8)
  volLabel.setVisibility(8)
  volSpinner.setVisibility(8)
  roomLabel.setVisibility(8)
  roomSpinner.setVisibility(8)
  revVolLabel.setVisibility(8)
  revVolSpinner.setVisibility(8)
  revTypeLabel.setVisibility(8)
  revTypeSpinner.setVisibility(8)
  revDelayLabel.setVisibility(8)
  revDelaySpinner.setVisibility(8)

  label("Save Format")
  local formatSpinner = makeSpinner(FORMAT_NAMES, 2, "Save Format")

  local previewBtn = makeButton("Play Preview")
  local stopBtn = makeButton("Stop Preview")
  local applyBtn = makeButton("Apply")

  local status = TextView(activity)
  status.setText("Ready")
  status.setTextSize(16)
  status.setPadding(0, 24, 0, 0)
  status.setTextIsSelectable(true)
  root.addView(status)

  -- ---------------- Helpers ----------------
  local function traceback(e)
    return tostring(e) .. "\n" .. tostring(debug.traceback())
  end

  function voSetStatus(msg)
    status.setText(msg)
    status.announceForAccessibility(msg)
  end

  local function copyText(text)
    local ok, err = pcall(function()
      local cm = activity.getSystemService(Context.CLIPBOARD_SERVICE)
      cm.setPrimaryClip(ClipData.newPlainText("Audio Video Editor error", text))
    end)
    if ok then
      Toast.makeText(activity, "Error copied", Toast.LENGTH_SHORT).show()
    else
      Toast.makeText(activity, "Could not copy: " .. tostring(err), Toast.LENGTH_LONG).show()
    end
  end

  -- The error dialog (with a Copy Error button) appears only when an error happens
  local function showErrorDialog(text)
    local ok, err = pcall(function()
      local b = AlertDialog.Builder(activity)
      b.setTitle("Error")
      b.setMessage(text)
      b.setPositiveButton("Copy Error", DialogInterface.OnClickListener {
        onClick = function(d, w) copyText(text) end
      })
      b.setNegativeButton("Close", DialogInterface.OnClickListener {
        onClick = function(d, w) end
      })
      b.show()
    end)
    if not ok then voSetStatus(text) end
  end

  function voReportError(where, err)
    lastError = where .. ": " .. tostring(err)
    voSetStatus(lastError)
    showErrorDialog(lastError)
  end

  local function showMain()
    voOnResult = false
    activity.setContentView(mainScrollView)
  end

  local function setBusy(busy)
    applyBtn.setEnabled(not busy)
    previewBtn.setEnabled(not busy)
    selectBtn.setEnabled(not busy)
    recBtn.setEnabled(not busy)
    playBtn.setEnabled(not busy)
    delBtn.setEnabled(not busy)
  end

  function voStopPreview()
    pcall(function() voStopSelPlayer() end)
    if player ~= nil then
      pcall(function() player.stop() end)
      pcall(function() player.release() end)
      player = nil
    end
  end

  function voPlayPreviewFile(path)
    voStopPreview()
    local ok, err = pcall(function()
      player = MediaPlayer()
      player.setDataSource(path)
      player.prepare()
      player.setOnCompletionListener(MediaPlayer.OnCompletionListener {
        onCompletion = function(mp) voSetStatus("Preview finished") end
      })
      player.start()
    end)
    if ok then
      voSetStatus("Playing preview")
    else
      voReportError("Preview error", err)
    end
  end

  function voFinished(msg)
    if string.sub(msg, 1, 6) == "Error:" then
      lastError = msg
      voSetStatus(msg)
      showErrorDialog(msg)
    else
      voSetStatus(msg)
    end
    setBusy(false)
    -- when the effect is ready, show the result screen (Main Screen, Share, Play, Delete)
    if string.sub(msg, 1, 5) == "Done." and resultPath ~= nil then
      local okExists = false
      pcall(function() okExists = File(resultPath).exists() end)
      if okExists then
        local ok, err = pcall(function() voShowResultScreen(msg, resultPath) end)
        if not ok then voReportError("Result screen error", err) end
      end
    end
  end

  function voResultFile(path)
    resultPath = tostring(path)
    voResultUri = nil
    voResultPublic = nil
    local res = nil
    pcall(function() res = exportToDownloads(resultPath, tostring(File(resultPath).getName())) end)
    if res then
      voResultUri = res.uri
      voResultPublic = res.path
    end
  end

  function voDeleteExport()
    pcall(function()
      if voResultUri ~= nil then activity.getContentResolver().delete(voResultUri, nil, nil) end
    end)
    pcall(function() if voResultPublic then File(voResultPublic).delete() end end)
    voResultUri = nil
    voResultPublic = nil
  end

  function voPreviewReady(path)
    setBusy(false)
    voPlayPreviewFile(path)
  end

  function voCleanup()
    pcall(function() voStopResPlayer() end)
    voStopPreview()
    pcall(function() if recorder ~= nil then voStopRecording() end end)
  end

  stopBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      voStopPreview()
      voSetStatus("Preview stopped")
    end
  })

  -- ---------------- Result screen: Main Screen, Share, Play, Delete ----------------
  function voStopResPlayer()
    if resPlayer ~= nil then
      pcall(function() resPlayer.stop() end)
      pcall(function() resPlayer.release() end)
      resPlayer = nil
    end
  end

  -- Share: opens the Android share sheet and closes this tool
  function voShareFile(path)
    local ext = string.lower(string.match(path, "%.([^.]+)$") or "")
    local mime = "audio/*"
    if ext == "m4a" then mime = "audio/mp4" elseif ext == "wav" then mime = "audio/x-wav" end
    local ok, err = pcall(function()
      local uri = nil
      -- best: a content address from the Android media index
      pcall(function()
        local JArray = luajava.bindClass("java.lang.reflect.Array")
        local StringC = luajava.bindClass("java.lang.String")
        local proj = JArray.newInstance(StringC, 1)
        JArray.set(proj, 0, "_id")
        local args = JArray.newInstance(StringC, 1)
        JArray.set(args, 0, path)
        local base = Uri.parse("content://media/external/audio/media")
        local cur = activity.getContentResolver().query(base, proj, "_data=?", args, nil)
        if cur ~= nil then
          if cur.moveToFirst() then
            uri = ContentUris.withAppendedId(base, cur.getLong(0))
          end
          cur.close()
        end
      end)
      if voResultUri ~= nil then uri = voResultUri end
      -- fallback: plain file address
      if uri == nil then
        pcall(function()
          local vb = luajava.newInstance("android.os.StrictMode$VmPolicy$Builder")
          StrictMode.setVmPolicy(vb.build())
        end)
        uri = Uri.fromFile(File(path))
      end
      local it = Intent(Intent.ACTION_SEND)
      it.setType(mime)
      it.putExtra(Intent.EXTRA_STREAM, uri)
      it.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
      local chooser = Intent.createChooser(it, "Share audio")
      chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      activity.startActivity(chooser)
    end)
    if not ok then
      voReportError("Share error", err)
    end
  end

  function voShowResultScreen(msg, path)
    local name = tostring(File(path).getName())
    local rscroll = ScrollView(activity)
    local box = LinearLayout(activity)
    box.setOrientation(1)
    box.setPadding(32, 32, 32, 32)
    rscroll.addView(box)

    local info = TextView(activity)
    info.setText(msg)
    info.setTextSize(18)
    info.setTextIsSelectable(true)
    box.addView(info)

    local function addBtn(text, fn)
      local b = Button(activity)
      b.setText(text)
      b.setOnClickListener(View.OnClickListener {
        onClick = function(v)
          local ok, err = xpcall(function() fn(b) end, traceback)
          if not ok then voReportError("Result screen error", err) end
        end
      })
      box.addView(b)
      return b
    end

    addBtn("Main Screen", function()
      voStopResPlayer()
      showMain()
      voSetStatus("Main screen")
    end)

    addBtn("Share", function()
      voStopResPlayer()
      voShareFile(path)
    end)

    addBtn("Play", function(b)
      if resPlayer ~= nil then
        local playingNow = false
        pcall(function() playingNow = resPlayer.isPlaying() end)
        if playingNow then
          pcall(function() resPlayer.pause() end)
          b.setText("Play")
          b.announceForAccessibility("Paused")
        else
          pcall(function() resPlayer.start() end)
          b.setText("Pause")
          b.announceForAccessibility("Playing")
        end
        return
      end
      local mp = MediaPlayer()
      mp.setDataSource(path)
      mp.prepare()
      mp.setOnCompletionListener(MediaPlayer.OnCompletionListener {
        onCompletion = function(m)
          pcall(function() m.release() end)
          resPlayer = nil
          b.setText("Play")
          b.announceForAccessibility("Finished playing")
        end
      })
      mp.start()
      resPlayer = mp
      b.setText("Pause")
      b.announceForAccessibility("Playing")
    end)

    addBtn("Delete", function()
      local builder = AlertDialog.Builder(activity)
      builder.setTitle("Delete")
      builder.setMessage("Delete " .. name .. " permanently?")
      builder.setPositiveButton("Delete", DialogInterface.OnClickListener {
        onClick = function(d, w)
          voStopResPlayer()
          local deleted = File(path).delete()
          pcall(voDeleteExport)
          showMain()
          if deleted then
            voSetStatus("Deleted " .. name)
          else
            voSetStatus("Could not delete " .. name)
          end
        end
      })
      builder.setNegativeButton("Cancel", DialogInterface.OnClickListener {
        onClick = function(d, w) end
      })
      builder.show()
    end)

    voStopPreview()
    voOnResult = true
    activity.setContentView(rscroll)
    info.announceForAccessibility(msg .. ". Main Screen, Share, Play and Delete buttons are shown")
  end

  -- ---------------- Play / Pause and Delete for the selected file ----------------
  -- Play and Pause is shown for any selected file. Delete Recording is shown only for
  -- recordings made with this tool (so your other files can never be deleted by mistake).
  local function isMyRecording(path)
    if path == nil then return false end
    local f = File(path)
    local name = tostring(f.getName())
    local parent = tostring(f.getParent())
    return string.sub(name, 1, 10) == "Recording_" and parent == OUT_DIR
  end

  function voStopSelPlayer()
    if selPlayer ~= nil then
      pcall(function() selPlayer.stop() end)
      pcall(function() selPlayer.release() end)
      selPlayer = nil
    end
    playBtn.setText("Play")
  end

  function voRefreshFileButtons()
    voStopSelPlayer()
    -- once a file is selected, the recording controls are not needed any more
    local recVis = 0
    if selectedPath ~= nil then recVis = 8 end
    recBtn.setVisibility(recVis)
    recModeLabel.setVisibility(recVis)
    recModeSpinner.setVisibility(recVis)
    if selectedPath ~= nil then
      playBtn.setVisibility(0)
    else
      playBtn.setVisibility(8)
    end
    if isMyRecording(selectedPath) then
      delBtn.setVisibility(0)
    else
      delBtn.setVisibility(8)
    end
  end

  -- Tap the selected file name to unselect the file
  fileText.setClickable(true)
  fileText.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      if selectedPath == nil then return end
      if not applyBtn.isEnabled() then
        voSetStatus("Please wait until the current work finishes")
        return
      end
      voStopPreview()
      selectedPath = nil
      selectedName = nil
      fileText.setText("Selected file: none")
      voRefreshFileButtons()
      voSetStatus("File unselected. You can select another file or record")
    end
  })

  playBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      if selectedPath == nil then return end
      if selPlayer ~= nil then
        local playingNow = false
        pcall(function() playingNow = selPlayer.isPlaying() end)
        if playingNow then
          pcall(function() selPlayer.pause() end)
          playBtn.setText("Play")
          voSetStatus("Paused")
        else
          pcall(function() selPlayer.start() end)
          playBtn.setText("Pause")
          voSetStatus("Playing")
        end
        return
      end
      voStopPreview()
      local ok, err = pcall(function()
        local mp = MediaPlayer()
        mp.setDataSource(selectedPath)
        mp.prepare()
        mp.setOnCompletionListener(MediaPlayer.OnCompletionListener {
          onCompletion = function(m)
            pcall(function() m.release() end)
            selPlayer = nil
            playBtn.setText("Play")
            voSetStatus("Finished playing")
          end
        })
        mp.start()
        selPlayer = mp
      end)
      if ok then
        playBtn.setText("Pause")
        voSetStatus("Playing")
      else
        selPlayer = nil
        playBtn.setText("Play")
        voReportError("Playback error", err)
      end
    end
  })

  delBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      local path = selectedPath
      if not isMyRecording(path) then return end
      local name = tostring(File(path).getName())
      local ok, err = pcall(function()
        local b = AlertDialog.Builder(activity)
        b.setTitle("Delete Recording")
        b.setMessage("Delete " .. name .. " permanently?")
        b.setPositiveButton("Delete", DialogInterface.OnClickListener {
          onClick = function(d, w)
            voStopSelPlayer()
            local deleted = File(path).delete()
            pcall(function()
              local ex = voRecExports[path]
              if ex then
                if ex.uri then activity.getContentResolver().delete(ex.uri, nil, nil)
                elseif ex.path then File(ex.path).delete() end
              end
            end)
            selectedPath = nil
            selectedName = nil
            fileText.setText("Selected file: none")
            voRefreshFileButtons()
            if deleted then
              voSetStatus("Recording deleted")
            else
              voSetStatus("Could not delete the recording")
            end
          end
        })
        b.setNegativeButton("Cancel", DialogInterface.OnClickListener {
          onClick = function(d, w) end
        })
        b.show()
      end)
      if not ok then voReportError("Delete error", err) end
    end
  })

  -- ---------------- Recording (microphone, saved as M4A in the Audio Video Editor folder) ----------------
  local function setRecordingUI(on)
    recording = on
    recBtn.setEnabled(true)
    if on then
      recBtn.setText("Stop Recording")
    else
      recBtn.setText("Start Recording")
    end
    applyBtn.setEnabled(not on)
    previewBtn.setEnabled(not on)
    selectBtn.setEnabled(not on)
    playBtn.setEnabled(not on)
    delBtn.setEnabled(not on)
  end

  local recWake = nil
  local recReason = nil

  -- keep the screen and the phone awake while recording
  local function keepAwake(on)
    pcall(function()
      if on then activity.getWindow().addFlags(128) else activity.getWindow().clearFlags(128) end
    end)
    if on then
      pcall(function()
        local pm = activity.getSystemService(Context.POWER_SERVICE)
        recWake = pm.newWakeLock(1, "EchoMaker:recording")
        recWake.acquire()
      end)
    else
      pcall(function() if recWake ~= nil and recWake.isHeld() then recWake.release() end end)
      recWake = nil
    end
  end

  -- called when Android itself stops the recording
  function voRecAutoStop(reason)
    if recorder ~= nil then
      recReason = reason
      voStopRecording()
    end
  end

  function voStopRecording()
    if recorder == nil then return end
    keepAwake(false)
    local r = recorder
    recorder = nil
    local okStop, errStop = pcall(function() r.stop() end)
    pcall(function() r.release() end)
    setRecordingUI(false)
    if okStop then
      local name = tostring(File(recPath).getName())
      selectedPath = recPath
      selectedName = nil
      pcall(function() voRecExports[recPath] = exportToDownloads(recPath, tostring(File(recPath).getName())) end)
      fileText.setText("Selected file: " .. name)
      voRefreshFileButtons()
      local secs = os.time() - recStart
      local prefix = ""
      if recReason ~= nil then
        prefix = "Recording was stopped by the phone (" .. recReason .. "). What you recorded so far is saved. "
        recReason = nil
      end
      voSetStatus(prefix .. "Recording saved and selected: " .. name .. ", " .. secs .. " seconds. Play and Delete buttons are now shown. You can also choose Voice Enhancer, Echo or Reverb. Tap the file name to unselect")
    else
      pcall(function() File(recPath).delete() end)
      voReportError("Recording error (recording may be too short)", errStop)
    end
  end

  local function startRecording()
    voStopPreview()
    local perm = "android.permission.RECORD_AUDIO"
    local granted = true
    pcall(function() granted = (activity.checkSelfPermission(perm) == 0) end)
    if not granted then
      pcall(function()
        local JArray = luajava.bindClass("java.lang.reflect.Array")
        local arr = JArray.newInstance(luajava.bindClass("java.lang.String"), 1)
        JArray.set(arr, 0, perm)
        activity.requestPermissions(arr, 77)
      end)
      voSetStatus("Microphone permission is needed. Please allow it, then tap Start Recording again")
      return
    end

    File(OUT_DIR).mkdirs()
    recPath = OUT_DIR .. "/Recording_" .. os.date("%Y%m%d_%H%M%S") .. ".m4a"

    -- High quality AAC: 48 kHz, 256 kbps stereo. If the phone cannot do that,
    -- the next best settings are tried automatically.
    local mode = recModeSpinner.getSelectedItemPosition() + 1
    local sources = REC_SOURCES[mode] or REC_SOURCES[1]
    local configs = { { 2, 48000, 256000 }, { 1, 48000, 192000 }, { 1, 44100, 128000 } }
    local r, lastErr = nil, nil
    for _, src in ipairs(sources) do
      for _, cfg in ipairs(configs) do
        if r == nil then
          local cand = nil
          local ok, err = pcall(function()
            cand = MediaRecorder()
            cand.setAudioSource(src)
            cand.setOutputFormat(2)          -- MPEG-4
            cand.setAudioEncoder(3)          -- AAC
            cand.setAudioChannels(cfg[1])
            cand.setAudioSamplingRate(cfg[2])
            cand.setAudioEncodingBitRate(cfg[3])
            cand.setOutputFile(recPath)
            pcall(function()
              cand.setOnInfoListener(MediaRecorder.OnInfoListener {
                onInfo = function(mr, what, extra)
                  if what == 800 or what == 801 then voRecAutoStop("limit reached, code " .. tostring(what)) end
                end
              })
              cand.setOnErrorListener(MediaRecorder.OnErrorListener {
                onError = function(mr, what, extra) voRecAutoStop("recorder error, code " .. tostring(what)) end
              })
            end)
            cand.prepare()
            cand.start()
          end)
          if ok then
            r = cand
          else
            lastErr = err
            pcall(function() if cand ~= nil then cand.release() end end)
            pcall(function() File(recPath).delete() end)
          end
        end
      end
    end

    if r ~= nil then
      recorder = r
      keepAwake(true)
      recStart = os.time()
      setRecordingUI(true)
      voSetStatus("Recording started. Keep the phone about 20 centimetres from your mouth. Tap Stop Recording when you finish")
    else
      voReportError("Recording error", lastErr)
    end
  end

  -- one button: Start Recording turns into Stop Recording and back
  recBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      if recording then
        voStopRecording()
      else
        startRecording()
      end
    end
  })

  -- ---------------- Enhancer Amount follows the chosen Voice Enhancer ----------------
  local toneAmtFor = 1   -- which enhancer the amount list currently belongs to

  local function loadToneAmounts(toneIdx, announce)
    local lv = TONE_LEVELS[toneIdx]
    if lv == nil then
      setSpinnerItems(toneAmtSpinner, { "Not needed, Voice Enhancer is off" }, 0)
      toneAmtSpinner.setEnabled(false)
      toneAmtLabel.setText("Enhancer Amount")
      toneAmtSpinner.setContentDescription("Enhancer Amount")
      toneAmtLabel.setVisibility(8)
      toneAmtSpinner.setVisibility(8)
    else
      setSpinnerItems(toneAmtSpinner, lv.names, lv.def - 1)
      toneAmtSpinner.setEnabled(true)
      toneAmtLabel.setVisibility(0)
      toneAmtSpinner.setVisibility(0)
      toneAmtLabel.setText(lv.label)
      toneAmtSpinner.setContentDescription(lv.label)
      if announce then
        voSetStatus(TONE_NAMES[toneIdx] .. " selected. Choose " .. lv.label .. " in the next dropdown")
      end
    end
    toneAmtFor = toneIdx
  end

  pcall(function()
    toneSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener {
      onItemSelected = function(parent, view, position, id)
        pcall(function()
          local idx = position + 1
          if idx ~= toneAmtFor then loadToneAmounts(idx, true) end
        end)
      end,
      onNothingSelected = function(parent) end
    })
  end)

  -- ---------------- Show Echo / Reverb options only when they are turned on ----------------
  local echoShown, revShown = false, false

  local function updateEchoOptions(announce)
    local on = countSpinner.getSelectedItemPosition() > 0
    local vis = 8
    if on then vis = 0 end
    delayLabel.setVisibility(vis)
    delaySpinner.setVisibility(vis)
    volLabel.setVisibility(vis)
    volSpinner.setVisibility(vis)
    if announce and on ~= echoShown then
      if on then
        voSetStatus("Echo on. Delay and Volume options are now shown")
      else
        voSetStatus("Echo off. Delay and Volume options are hidden")
      end
    end
    echoShown = on
  end

  local function updateReverbOptions(announce)
    local on = revSpinner.getSelectedItemPosition() > 0
    local vis = 8
    if on then vis = 0 end
    roomLabel.setVisibility(vis)
    roomSpinner.setVisibility(vis)
    revVolLabel.setVisibility(vis)
    revVolSpinner.setVisibility(vis)
    revTypeLabel.setVisibility(vis)
    revTypeSpinner.setVisibility(vis)
    revDelayLabel.setVisibility(vis)
    revDelaySpinner.setVisibility(vis)
    if announce and on ~= revShown then
      if on then
        voSetStatus("Reverb on. Room Size, Type, Delay and Volume options are now shown")
      else
        voSetStatus("Reverb off. Room Size, Type, Delay and Volume options are hidden")
      end
    end
    revShown = on
  end

  local moveShown = false

  local function updateMoveOptions(announce)
    local on = moveSpinner.getSelectedItemPosition() > 0
    local vis = 8
    if on then vis = 0 end
    moveSpeedLabel.setVisibility(vis)
    moveSpeedSpinner.setVisibility(vis)
    moveWidthLabel.setVisibility(vis)
    moveWidthSpinner.setVisibility(vis)
    if announce and on ~= moveShown then
      if on then
        voSetStatus("Sound Movement on. Movement Speed and Movement Width options are now shown")
      else
        voSetStatus("Sound Movement off. Speed and Width options are hidden")
      end
    end
    moveShown = on
  end

  local vcShown = false

  local function updateVcOptions(announce)
    local pos = vcSpinner.getSelectedItemPosition()
    local on = pos > 0 and pos ~= 8          -- Robot has a fixed tone, no amount
    local vis = 8
    if on then vis = 0 end
    vcAmtLabel.setVisibility(vis)
    vcAmtSpinner.setVisibility(vis)
    if announce and on ~= vcShown then
      if on then
        voSetStatus("Voice Changer on. The Amount option is now shown")
      else
        voSetStatus("Voice Changer amount option is hidden")
      end
    end
    vcShown = on
  end

  local function onSelected(fn)
    return AdapterView.OnItemSelectedListener {
      onItemSelected = function(parent, view, position, id) pcall(fn) end,
      onNothingSelected = function(parent) end
    }
  end

  pcall(function() countSpinner.setOnItemSelectedListener(onSelected(function() updateEchoOptions(true) end)) end)
  pcall(function() revSpinner.setOnItemSelectedListener(onSelected(function() updateReverbOptions(true) end)) end)
  pcall(function() moveSpinner.setOnItemSelectedListener(onSelected(function() updateMoveOptions(true) end)) end)
  pcall(function() vcSpinner.setOnItemSelectedListener(onSelected(function() updateVcOptions(true) end)) end)

  -- ---------------- Processing (runs in a background thread) ----------------
  local function startProcess(isPreview)
    if selectedPath == nil then
      Toast.makeText(activity, "Please select an audio file first", Toast.LENGTH_SHORT).show()
      voSetStatus("Please select an audio file first")
      return
    end

    voStopPreview()

    local count = countSpinner.getSelectedItemPosition()   -- 0 = Off
    local delayMs = DELAYS[delaySpinner.getSelectedItemPosition() + 1]
    local volPct = VOLUMES[volSpinner.getSelectedItemPosition() + 1]
    local revPct = REV_LEVELS[revSpinner.getSelectedItemPosition() + 1]
    local roomIdx = roomSpinner.getSelectedItemPosition() + 1
    local revVol = REV_VOLUMES[revVolSpinner.getSelectedItemPosition() + 1] or 100
    local revTypeIdx = revTypeSpinner.getSelectedItemPosition() + 1
    local revDelayMs = REV_DELAYS[revDelaySpinner.getSelectedItemPosition() + 1] or -1
    local kbps = FORMAT_KBPS[formatSpinner.getSelectedItemPosition() + 1] or 0
    local panMode = moveSpinner.getSelectedItemPosition() + 1   -- 1 = Off
    local panCycle = MOVE_SPEEDS[moveSpeedSpinner.getSelectedItemPosition() + 1] or 6
    local panWidth = (MOVE_WIDTHS[moveWidthSpinner.getSelectedItemPosition() + 1] or 100) / 100
    local toneIdx = toneSpinner.getSelectedItemPosition() + 1   -- 1 = Off
    if toneAmtFor ~= toneIdx then loadToneAmounts(toneIdx, false) end
    local toneVal = 1
    local toneLv = TONE_LEVELS[toneIdx]
    if toneLv ~= nil then
      local pos = toneAmtSpinner.getSelectedItemPosition() + 1
      toneVal = toneLv.values[pos] or toneLv.values[toneLv.def]
    end

    local noiseIdx = noiseSpinner.getSelectedItemPosition()          -- 0 = Off
    local vcIdx = vcSpinner.getSelectedItemPosition() + 1            -- 1 = Off
    local vcAmt = VC_AMT[vcAmtSpinner.getSelectedItemPosition() + 1] or 1
    local nrMu, nrBeta = 0, 0
    if noiseIdx > 0 then nrMu, nrBeta = NOISE_MU[noiseIdx], NOISE_BETA[noiseIdx] end
    local vcOn, vcPitch, vcForm, vcMono, vcVibD, vcVibHz = 0, 0, 0, 0, 0, 0
    if vcIdx > 1 then
      local pr = VC_PARAMS[vcIdx]
      vcOn = 1
      vcPitch = math.max(-14, math.min(14, (pr.p or 0) * vcAmt))
      vcForm = math.max(-9, math.min(9, (pr.f or 0) * vcAmt))
      vcMono = pr.mono or 0
      vcVibD = pr.vibD or 0
      vcVibHz = pr.vibHz or 0
    end

    if count == 0 and revPct == 0 and toneIdx == 1 and panMode == 1 and noiseIdx == 0 and vcIdx == 1 then
      Toast.makeText(activity, "Please turn on Noise Reducer, Voice Changer, Sound Movement, Voice Enhancer, Echo Count or Reverb Level", Toast.LENGTH_SHORT).show()
      voSetStatus("Please turn on Noise Reducer, Voice Changer, Sound Movement, Voice Enhancer, Echo Count or Reverb Level")
      return
    end

    -- name of what is being applied, used in every status message
    local parts = {}
    if noiseIdx > 0 then parts[#parts + 1] = "noise reduction at " .. string.lower(NOISE_NAMES[noiseIdx + 1]) .. " level" end
    if vcIdx > 1 then parts[#parts + 1] = "voice changer " .. VC_NAMES[vcIdx] end
    if panMode > 1 then parts[#parts + 1] = MOVE_WHAT[panMode] end
    if toneIdx > 1 then
      if toneIdx == 11 then
        parts[#parts + 1] = TONE_WHAT[toneIdx] .. " by " .. string.format("%+d", toneVal) .. " semitones"
      elseif toneIdx == 2 or toneIdx == 6 then
        parts[#parts + 1] = TONE_WHAT[toneIdx] .. " plus " .. string.format("%d", toneVal) .. " dB"
      else
        parts[#parts + 1] = TONE_WHAT[toneIdx] .. " at " .. string.format("%d", math.floor(toneVal * 100 + 0.5)) .. " percent"
      end
    end
    if count > 0 then parts[#parts + 1] = "echo" end
    if revPct > 0 then parts[#parts + 1] = "reverb" end
    local what = parts[1]
    for pi = 2, #parts do
      if pi == #parts then
        what = what .. " and " .. parts[pi]
      else
        what = what .. ", " .. parts[pi]
      end
    end

    local outPath
    local maxSeconds
    if isPreview then
      outPath = PREVIEW_FILE
      maxSeconds = PREVIEW_SECONDS
      voSetStatus("Applying " .. what .. " to the first " .. PREVIEW_SECONDS .. " seconds for preview, please wait")
    else
      File(OUT_DIR).mkdirs()
      local name = selectedName or tostring(File(selectedPath).getName())
      local base = string.gsub(name, "%.[^.]+$", "")
      outPath = OUT_DIR .. "/" .. base
      if noiseIdx > 0 then
        outPath = outPath .. "_Denoise" .. NOISE_TAGS[noiseIdx + 1]
      end
      if vcIdx > 1 then
        outPath = outPath .. "_Voice" .. VC_TAGS[vcIdx]
        if vcMono == 0 and vcAmt ~= 1 then outPath = outPath .. "_" .. math.floor(vcAmt * 100 + 0.5) .. "pct" end
      end
      if panMode > 1 then
        outPath = outPath .. "_Move" .. MOVE_TAGS[panMode] .. "_" .. panCycle .. "s_" .. math.floor(panWidth * 100 + 0.5) .. "pct"
      end
      if toneIdx > 1 then
        local amtTag
        if toneIdx == 11 then
          amtTag = string.format("%+d", toneVal) .. "st"
        elseif toneIdx == 2 or toneIdx == 6 then
          amtTag = string.format("%d", toneVal) .. "dB"
        else
          amtTag = string.format("%d", math.floor(toneVal * 100 + 0.5)) .. "pct"
        end
        outPath = outPath .. "_" .. TONE_TAG[toneIdx] .. "_" .. amtTag
      end
      if count > 0 then
        outPath = outPath .. "_echo_" .. count .. "x_" .. delayMs .. "ms_" .. volPct .. "pct"
      end
      if revPct > 0 then
        outPath = outPath .. "_reverb_" .. revPct .. "pct_" .. string.gsub(ROOM_NAMES[roomIdx], " ", "")
        if revTypeIdx > 1 then
          outPath = outPath .. "_" .. REV_TYPE_TAGS[revTypeIdx]
        end
        if revDelayMs >= 0 then
          outPath = outPath .. "_pre" .. revDelayMs .. "ms"
        end
        if revVol ~= 100 then
          outPath = outPath .. "_vol" .. revVol .. "pct"
        end
      end
      if kbps > 0 then
        outPath = outPath .. ".m4a"
      else
        outPath = outPath .. ".wav"
      end
      maxSeconds = 0
      voSetStatus("Applying " .. what .. ", please wait")
    end

    setBusy(true)

    thread(function(inPath, outFile, count, delayMs, volPct, maxSeconds, pcmFile, revPct, roomIdx, upmix, what, kbps, toneIdx, toneVal, revVol, revTypeIdx, revDelayMs, panMode, panCycle, panWidth, scaleSemis, nrMu, nrBeta, vcOn, vcPitch, vcForm, vcMono, vcVibD, vcVibHz)
      require "import"
      import "android.media.*"
      import "java.io.*"
      import "java.nio.ByteBuffer"
      import "java.nio.ByteOrder"
      local Array = luajava.bindClass("java.lang.reflect.Array")
      local shortType = luajava.bindClass("java.lang.Short").TYPE
      local byteType = luajava.bindClass("java.lang.Byte").TYPE
      local LE = ByteOrder.LITTLE_ENDIAN
      pcall(function() luajava.bindClass("android.os.Process").setThreadPriority(6) end)

      -- Spoken progress: at most every 10 percent, and never faster than every 2 seconds,
      -- so the screen reader can finish speaking one number before the next one comes.
      local function makeAnnouncer(prefix)
        local lastStep, lastTime = -1, 0
        return function(pct, force)
          pct = math.floor(pct)
          if pct > 100 then pct = 100 end
          if pct < 0 then pct = 0 end
          local step = math.floor(pct / 10) * 10
          if step <= lastStep then return end
          local now = os.time()
          if (not force) and lastStep >= 0 and now - lastTime < 2 then return end
          lastStep = step
          lastTime = now
          call("voSetStatus", prefix .. step .. " percent")
        end
      end

      -- Voice Enhancer presets, same order as TONE_NAMES (index 1 = Off).
      -- eq: { type, frequency Hz, gain dB, Q }   hp = high-pass (rumble cut), ls = low shelf (bass),
      --     pk = peaking (a band), hs = high shelf (treble / air)
      -- comp: thr = threshold (0..1 of full scale), ratio, att/rel in ms, make = makeup dB
      -- deess: f = sibilance frequency, thr = threshold, amt = strength
      -- sat = soft saturation (warmth), trim = output level change in dB
      local TONES = {
        [2] = { eq = { { "hp", 30, 0, 0.7 }, { "ls", 110, 7, 0.7 }, { "pk", 300, -2, 1.0 } },
                comp = { thr = 0.22, ratio = 2.5, att = 10, rel = 120, make = 0 }, trim = -3 },
        [3] = { eq = { { "hp", 40, 0, 0.7 }, { "ls", 140, 5, 0.7 }, { "pk", 300, 2, 0.9 }, { "hs", 6500, -3, 0.7 } },
                comp = { thr = 0.22, ratio = 2.2, att = 12, rel = 140, make = 0 }, sat = 0.25, trim = -3 },
        [4] = { eq = { { "hp", 60, 0, 0.7 }, { "ls", 120, 3, 0.7 }, { "pk", 220, 2.5, 0.9 }, { "pk", 3500, 1, 1.0 }, { "hs", 9000, -2, 0.7 } },
                comp = { thr = 0.22, ratio = 2.2, att = 12, rel = 150, make = 0 }, sat = 0.3, trim = -2 },
        [5] = { eq = { { "hp", 85, 0, 0.7 }, { "pk", 300, -2.5, 1.1 }, { "pk", 3200, 3.5, 1.0 }, { "hs", 9500, 3, 0.7 } },
                comp = { thr = 0.2, ratio = 3, att = 5, rel = 90, make = 1 },
                deess = { f = 5500, thr = 0.05, amt = 0.5 }, trim = -1 },
        [6] = { eq = { { "hp", 70, 0, 0.7 }, { "pk", 3500, 2, 0.9 }, { "hs", 5500, 6, 0.7 } },
                deess = { f = 6000, thr = 0.045, amt = 0.6 }, trim = -3 },
        [7] = { eq = { { "hp", 70, 0, 0.7 }, { "ls", 110, 3, 0.7 }, { "pk", 330, -1.5, 1.0 }, { "pk", 3000, 2.5, 0.9 }, { "hs", 10000, 2.5, 0.7 } },
                comp = { thr = 0.22, ratio = 2, att = 15, rel = 160, make = 0 },
                deess = { f = 5500, thr = 0.06, amt = 0.4 }, sat = 0.15, trim = -1 },
        [8] = { eq = { { "hp", 80, 0, 0.7 }, { "ls", 100, 3, 0.7 }, { "pk", 350, -2, 1.0 }, { "pk", 4000, 3, 0.9 }, { "hs", 11000, 3.5, 0.7 } },
                comp = { thr = 0.2, ratio = 2.5, att = 10, rel = 110, make = 0.5 }, trim = -2 },
        [9] = { eq = { { "hp", 110, 0, 0.7 }, { "ls", 150, 4, 0.7 }, { "pk", 2800, 4.5, 1.1 } },
                comp = { thr = 0.15, ratio = 4, att = 3, rel = 80, make = 3 },
                deess = { f = 5500, thr = 0.05, amt = 0.5 }, sat = 0.4, trim = -1 },
        -- Loudspeaker: narrow band like a PA horn speaker (bass and top cut, honky middle),
        -- strong compression and a little distortion. Strength also narrows the band.
        [10] = { eq = { { "hp", 300, 0, 0.7 }, { "lp", 5500, 0, 0.7 }, { "pk", 1500, 5, 1.0 }, { "pk", 3000, 3, 1.0 } },
                 comp = { thr = 0.12, ratio = 4, att = 5, rel = 80, make = 4 }, sat = 0.6, trim = -2 },
      }

      -- Biquad filter coefficients (RBJ audio EQ cookbook), already divided by a0
      local function biquad(kind, f, gdb, q, rate)
        local w0 = 2 * math.pi * f / rate
        local cw, sw = math.cos(w0), math.sin(w0)
        local b0, b1, b2, a0, a1, a2
        if kind == "hp" then
          local alpha = sw / (2 * 0.7071)
          b0 = (1 + cw) / 2; b1 = -(1 + cw); b2 = (1 + cw) / 2
          a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha
        elseif kind == "lp" then
          local alpha = sw / (2 * 0.7071)
          b0 = (1 - cw) / 2; b1 = 1 - cw; b2 = (1 - cw) / 2
          a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha
        else
          local A = 10 ^ (gdb / 40)
          if kind == "pk" then
            local alpha = sw / (2 * q)
            b0 = 1 + alpha * A; b1 = -2 * cw; b2 = 1 - alpha * A
            a0 = 1 + alpha / A; a1 = -2 * cw; a2 = 1 - alpha / A
          else
            local alpha = sw / 2 * math.sqrt(2)
            local sA = math.sqrt(A)
            if kind == "ls" then
              b0 = A * ((A + 1) - (A - 1) * cw + 2 * sA * alpha)
              b1 = 2 * A * ((A - 1) - (A + 1) * cw)
              b2 = A * ((A + 1) - (A - 1) * cw - 2 * sA * alpha)
              a0 = (A + 1) + (A - 1) * cw + 2 * sA * alpha
              a1 = -2 * ((A - 1) + (A + 1) * cw)
              a2 = (A + 1) + (A - 1) * cw - 2 * sA * alpha
            else
              b0 = A * ((A + 1) + (A - 1) * cw + 2 * sA * alpha)
              b1 = -2 * A * ((A - 1) + (A + 1) * cw)
              b2 = A * ((A + 1) + (A - 1) * cw - 2 * sA * alpha)
              a0 = (A + 1) - (A - 1) * cw + 2 * sA * alpha
              a1 = 2 * ((A - 1) - (A + 1) * cw)
              a2 = (A + 1) - (A - 1) * cw - 2 * sA * alpha
            end
          end
        end
        return b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
      end

      -- Room settings, same order as ROOM_NAMES:
      -- scale = size of the room, rt = decay time in seconds,
      -- damp = how dark/warm the tail is, pre = pre-delay in seconds
      local ROOMS = {
        { scale = 0.7, rt = 0.6, damp = 0.20, pre = 0.006 },
        { scale = 1.0, rt = 1.1, damp = 0.25, pre = 0.012 },
        { scale = 1.4, rt = 1.8, damp = 0.30, pre = 0.020 },
        { scale = 1.8, rt = 2.8, damp = 0.35, pre = 0.030 },
        { scale = 2.2, rt = 4.0, damp = 0.40, pre = 0.040 },
      }

      -- Reverb types, same order as REV_TYPE_NAMES:
      -- rtMul / scaleMul change the decay time and the size of the chosen room,
      -- damp = darkness of the tail, wetLP = low-pass on the reverb (Hz),
      -- wobble = slow water-like movement of the reverb
      local REV_TYPES = {
        { rtMul = 1.0, scaleMul = 1.0 },
        { rtMul = 1.3, scaleMul = 1.1, damp = 0.70, wetLP = 1800, wobble = true, wobDepth = 60, wobRate = 0.6 },
        { rtMul = 1.8, scaleMul = 1.5, damp = 0.35 },
        { rtMul = 0.5, scaleMul = 0.6, damp = 0.05 },
        { rtMul = 1.5, scaleMul = 0.8, damp = 0.02 },
        { rtMul = 1.1, scaleMul = 0.9, damp = 0.15, wetLP = 9000 },
        { rtMul = 0.55, scaleMul = 0.8, damp = 0.30, wetLP = 10000 },
        { rtMul = 1.3, scaleMul = 1.3, damp = 0.55, wetLP = 6000 },
        { rtMul = 2.0, scaleMul = 1.7, damp = 0.40, wetLP = 7000 },
        { rtMul = 1.6, scaleMul = 1.2, damp = 0.45, wetLP = 5500, wobble = true, wobDepth = 18, wobRate = 0.35 },
      }

      -- true only when we must make an M4A file (never for the 30 second preview)
      local encode = (maxSeconds == 0 and kbps > 0)
      local finalFile = outFile
      local fellBack, fallbackReason = false, ""
      local activeSink = nil

      -- Direct M4A (AAC) writer: the processed audio goes straight into the encoder
      -- block by block, so no big temporary WAV file is made and nothing is read twice.
      local function makeM4aSink(m4aPath, rateKbps, rate, ch)
        if ch > 2 then error("AAC supports only mono or stereo") end
        local FRAME = ch * 2
        local sink = { enc = nil, muxer = nil, started = false, track = -1,
                       done = false, bytes = 0, info = MediaCodec.BufferInfo() }

        local function close()
          pcall(function() if sink.enc ~= nil then sink.enc.stop() end end)
          pcall(function() if sink.enc ~= nil then sink.enc.release() end end)
          pcall(function() if sink.muxer ~= nil then sink.muxer.release() end end)
          sink.enc = nil
          sink.muxer = nil
        end

        local sok, serr = pcall(function()
          local mime = "audio/mp4a-latm"
          local ef = MediaFormat.createAudioFormat(mime, rate, ch)
          ef.setInteger(MediaFormat.KEY_AAC_PROFILE, 2)
          ef.setInteger(MediaFormat.KEY_BIT_RATE, rateKbps * 1000)
          ef.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 65536)
          sink.enc = MediaCodec.createEncoderByType(mime)
          sink.enc.configure(ef, nil, nil, 1)
          sink.enc.start()
          sink.muxer = MediaMuxer(m4aPath, 0)
        end)
        if not sok then
          close()
          pcall(function() File(m4aPath).delete() end)
          error(serr, 0)
        end

        -- take every finished piece out of the encoder and hand it to the muxer
        function sink.drain(timeoutUs)
          while true do
            local info = sink.info
            local oidx = sink.enc.dequeueOutputBuffer(info, timeoutUs)
            if oidx >= 0 then
              local ob = sink.enc.getOutputBuffer(oidx)
              local size = info.size
              local flags = info.flags
              local isConfig = (math.floor(flags / 2) % 2 == 1)
              if size > 0 and not isConfig then
                if not sink.started then error("Encoder gave audio before it was ready") end
                ob.position(info.offset)
                ob.limit(info.offset + size)
                sink.muxer.writeSampleData(sink.track, ob, info)
              end
              sink.enc.releaseOutputBuffer(oidx, false)
              if math.floor(flags / 4) % 2 == 1 then
                sink.done = true
                return
              end
            elseif oidx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED then
              sink.track = sink.muxer.addTrack(sink.enc.getOutputFormat())
              sink.muxer.start()
              sink.started = true
            elseif oidx == MediaCodec.INFO_TRY_AGAIN_LATER then
              return
            end
          end
        end

        -- send n bytes of 16-bit PCM to the encoder
        function sink.write(bytes, nBytes)
          local pos = 0
          local waits = 0
          while pos < nBytes do
            local idx = sink.enc.dequeueInputBuffer(10000)
            if idx >= 0 then
              waits = 0
              local ib = sink.enc.getInputBuffer(idx)
              ib.clear()
              local want = math.min(ib.capacity(), nBytes - pos)
              want = want - (want % FRAME)
              if want <= 0 then
                pos = nBytes -- less than one sample frame left, nothing to send
              else
                local pts = math.floor(sink.bytes / FRAME * 1000000 / rate)
                ib.put(bytes, pos, want)
                sink.enc.queueInputBuffer(idx, 0, want, pts, 0)
                sink.bytes = sink.bytes + want
                pos = pos + want
              end
              sink.drain(0)
            else
              waits = waits + 1
              if waits > 1500 then error("Encoder is not responding") end
              sink.drain(10000)
            end
          end
        end

        function sink.finish()
          local idx = -1
          local waits = 0
          while idx < 0 do
            idx = sink.enc.dequeueInputBuffer(10000)
            if idx < 0 then
              waits = waits + 1
              if waits > 1500 then error("Encoder is not responding") end
              sink.drain(0)
            end
          end
          local pts = math.floor(sink.bytes / FRAME * 1000000 / rate)
          sink.enc.queueInputBuffer(idx, 0, 0, pts, 4)
          waits = 0
          while not sink.done do
            sink.drain(10000)
            waits = waits + 1
            if waits > 1500 then error("Encoder is not responding") end
          end
          if not sink.started then error("Encoder produced no audio") end
          sink.muxer.stop()
          sink.started = false
          close()
        end

        function sink.abort()
          close()
          pcall(function() File(m4aPath).delete() end)
        end

        return sink
      end

      local function checkCancel() end

  local function wsolaStretchPcm(inPath, outPath, ch, rate, s, onProgress)
      local floor = math.floor
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local N = (rate >= 32000) and 2048 or 1024
      local Hs = floor(N / 2)
      local Ha = Hs / s
      local tol = floor(N / 4)
      local D = (rate >= 32000) and 8 or 4
      local fb = 2 * ch
      local monoPath = outPath .. ".mono"
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local fm = nil
      local fmtCache = {}
      local function fmtFor(n)
          local f = fmtCache[n]
          if f == nil then
              f = "<" .. srep("h", n)
              fmtCache[n] = f
          end
          return f
      end
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          if inFrames < N * 2 then error("The audio is too short for a scale change") end
          fin:seek("set", 0)

          -- a small mono copy (every D-th frame) used to find the best joining points
          local fmw = assert(io.open(monoPath, "wb"))
          local blockFrames = D * 2048
          local pos = 0
          while pos < inFrames do
              checkCancel()
              local n = math.min(blockFrames, inFrames - pos)
              local data = fin:read(n * fb)
              if not data then break end
              local got = floor(#data / fb)
              if got <= 0 then break end
              local vals = { sunpack(fmtFor(got * ch), data) }
              local outv = {}
              local cnt = 0
              if ch == 2 then
                  for i = 0, got - 1, D do
                      cnt = cnt + 1
                      outv[cnt] = (vals[i * 2 + 1] + vals[i * 2 + 2]) // 2
                  end
              elseif ch == 1 then
                  for i = 0, got - 1, D do
                      cnt = cnt + 1
                      outv[cnt] = vals[i + 1]
                  end
              else
                  for i = 0, got - 1, D do
                      local sum = 0
                      for c = 1, ch do sum = sum + vals[i * ch + c] end
                      cnt = cnt + 1
                      outv[cnt] = sum // ch
                  end
              end
              if cnt > 0 then fmw:write(spack(fmtFor(cnt), tunpack(outv, 1, cnt))) end
              pos = pos + got
          end
          fmw:close()
          fm = assert(io.open(monoPath, "rb"))
          local monoLen = floor(fm:seek("end") / 2)

          local function readMono(startIdx, count)
              if startIdx >= 0 and startIdx + count <= monoLen then
                  fm:seek("set", startIdx * 2)
                  local data = fm:read(count * 2)
                  if data and #data == count * 2 then
                      return { sunpack(fmtFor(count), data) }
                  end
              end
              local t = {}
              for i = 1, count do t[i] = 0 end
              local from = startIdx
              local skip = 0
              if from < 0 then skip = -from; from = 0 end
              if from >= monoLen then return t end
              local take = math.min(count - skip, monoLen - from)
              if take <= 0 then return t end
              fm:seek("set", from * 2)
              local data = fm:read(take * 2)
              if not data then return t end
              local got = floor(#data / 2)
              if got <= 0 then return t end
              local vals = { sunpack(fmtFor(got), data) }
              for i = 1, got do t[skip + i] = vals[i] end
              return t
          end

          -- Hann window, repeated for every channel so the loops below stay flat
          local winE = {}
          for i = 0, N - 1 do
              local w = 0.5 - 0.5 * math.cos(2 * math.pi * i / N)
              for c = 1, ch do winE[i * ch + c] = w end
          end

          local Mdec = floor(Hs / D)
          local tolDec = floor(tol / D)
          local outTarget = floor(inFrames * s)
          local fmtN = fmtFor(N * ch)
          local fmtH = fmtFor(Hs * ch)
          local cntH = Hs * ch
          local tail = {}
          for i = 1, cntH do tail[i] = 0 end
          local out = {}

          -- candidate shifts are tried from the middle outwards, so a good match is found first
          -- and the worse ones can be dropped early
          local order = { tolDec }
          for d = 1, tolDec do
              order[#order + 1] = tolDec - d
              order[#order + 1] = tolDec + d
          end
          local nOrder = #order

          local written = 0
          local prevPos = 0
          local k = 0
          while written < outTarget do
              checkCancel()
              local nominal = floor(k * Ha)
              local posIn
              if k == 0 then
                  posIn = 0
              else
                  local target = readMono(floor((prevPos + Hs) / D), Mdec)
                  local nomDec = floor(nominal / D)
                  local cand = readMono(nomDec - tolDec, 2 * tolDec + Mdec)
                  local best, bestOff = nil, tolDec
                  for oi = 1, nOrder do
                      local off = order[oi]
                      local sum = 0
                      local i = 1
                      while i <= Mdec do
                          local e = i + 15
                          if e > Mdec then e = Mdec end
                          for q = i, e do
                              local d = cand[off + q] - target[q]
                              if d < 0 then d = -d end
                              sum = sum + d
                          end
                          if best ~= nil and sum >= best then break end
                          i = e + 1
                      end
                      if best == nil or sum < best then
                          best = sum
                          bestOff = off
                          if sum == 0 then break end
                      end
                  end
                  posIn = nominal + (bestOff - tolDec) * D
              end
              if posIn < 0 then posIn = 0 end
              if posIn > inFrames - N then
                  if nominal > inFrames - N then break end
                  posIn = inFrames - N
              end

              fin:seek("set", posIn * fb)
              local data = fin:read(N * fb)
              if not data or #data < N * fb then break end
              local x = { sunpack(fmtN, data) }

              for j = 1, cntH do
                  local v = tail[j] + winE[j] * x[j]
                  if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                  out[j] = (v + 0.5) // 1
              end
              fout:write(spack(fmtH, tunpack(out, 1, cntH)))
              written = written + Hs

              for j = 1, cntH do
                  tail[j] = winE[cntH + j] * x[cntH + j]
              end
              prevPos = posIn
              k = k + 1
              if onProgress and k % 20 == 0 then onProgress(posIn * 100 / inFrames) end
          end
          if written <= 0 then error("The scale could not be changed for this audio") end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      pcall(function() if fm then fm:close() end end)
      pcall(function() File(monoPath).delete() end)
      if not ok then error(err, 0) end
  end

  local function resamplePcmFile(inPath, outPath, ch, factor, onProgress)
      local floor = math.floor
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local fb = 2 * ch
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          local outFrames = floor(inFrames / factor)
          if outFrames <= 0 then error("There is no audio to change") end
          local fmtCache = {}
          local function fmtFor(n)
              local f = fmtCache[n]
              if f == nil then
                  f = "<" .. srep("h", n)
                  fmtCache[n] = f
              end
              return f
          end
          local out = {}
          local i = 0
          while i < outFrames do
              checkCancel()
              local n = math.min(2048, outFrames - i)
              local startIn = floor(i * factor)
              local endIn = floor((i + n - 1) * factor) + 1
              if endIn > inFrames - 1 then endIn = inFrames - 1 end
              fin:seek("set", startIn * fb)
              local data = fin:read((endIn - startIn + 1) * fb)
              if not data then break end
              local got = floor(#data / fb)
              if got <= 0 then break end
              local vals = { sunpack(fmtFor(got * ch), data) }
              local last = got - 1
              if ch == 2 then
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      local p1, p2 = rel * 2, rel2 * 2
                      local a, b = vals[p1 + 1], vals[p2 + 1]
                      out[k * 2 + 1] = (a + (b - a) * fr + 0.5) // 1
                      a, b = vals[p1 + 2], vals[p2 + 2]
                      out[k * 2 + 2] = (a + (b - a) * fr + 0.5) // 1
                  end
              elseif ch == 1 then
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      local a, b = vals[rel + 1], vals[rel2 + 1]
                      out[k + 1] = (a + (b - a) * fr + 0.5) // 1
                  end
              else
                  for k = 0, n - 1 do
                      local pos = (i + k) * factor
                      local i0 = floor(pos)
                      local fr = pos - i0
                      local rel = i0 - startIn
                      if rel > last then rel = last end
                      local rel2 = rel + 1
                      if rel2 > last then rel2 = rel end
                      for c = 1, ch do
                          local a = vals[rel * ch + c]
                          local b = vals[rel2 * ch + c]
                          out[k * ch + c] = (a + (b - a) * fr + 0.5) // 1
                      end
                  end
              end
              local cnt = n * ch
              fout:write(spack(fmtFor(cnt), tunpack(out, 1, cnt)))
              i = i + n
              if onProgress then onProgress(i * 100 / outFrames) end
          end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
  end

  -- Noise Reducer: spectral noise reduction (short-time Fourier transform, decision-directed Wiener gain).
  -- The noise profile is measured automatically from the quietest parts of the file.
  -- mu: how hard the noise is removed, beta: the lowest gain a frequency can be pushed down to.
  local function noiseReducePcm(inPath, outPath, ch, rate, mu, beta, onProgress)
      local floor, sqrt, sin, cos, pi = math.floor, math.sqrt, math.sin, math.cos, math.pi
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local N = (rate >= 32000) and 512 or 256
      local H = N // 2
      local fb = 2 * ch
      local mono = (ch == 1)
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local fmtCache = {}
      local function fmtFor(n)
          local f = fmtCache[n]
          if f == nil then
              f = "<" .. srep("h", n)
              fmtCache[n] = f
          end
          return f
      end
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          if inFrames < N * 4 then error("The audio is too short for noise reduction") end

          -- FFT tables
          local rev = {}
          local bitsN = 0
          while (1 << bitsN) < N do bitsN = bitsN + 1 end
          for i = 0, N - 1 do
              local r, x = 0, i
              for _ = 1, bitsN do
                  r = (r << 1) | (x & 1)
                  x = x >> 1
              end
              rev[i + 1] = r + 1
          end
          local fwr, fwi, iwi = {}, {}, {}
          for m = 0, H - 1 do
              local a = 2 * pi * m / N
              fwr[m + 1] = cos(a)
              fwi[m + 1] = -sin(a)
              iwi[m + 1] = sin(a)
          end
          local win = {}
          for i = 0, N - 1 do win[i + 1] = sin(pi * (i + 0.5) / N) end

          local function fft(re, im, wi)
              local len = 2
              while len <= N do
                  local half = len // 2
                  local step = N // len
                  for i = 1, N, len do
                      local k = 1
                      for j = i, i + half - 1 do
                          local c, s = fwr[k], wi[k]
                          local u = j + half
                          local ur, ui = re[u], im[u]
                          local tr = ur * c - ui * s
                          local ti = ur * s + ui * c
                          local jr, ji = re[j], im[j]
                          re[u] = jr - tr
                          im[u] = ji - ti
                          re[j] = jr + tr
                          im[j] = ji + ti
                          k = k + step
                      end
                  end
                  len = len * 2
              end
          end

          local re, im = {}, {}
          local re2, im2 = {}, {}
          for i = 1, N do re[i] = 0; im[i] = 0; re2[i] = 0; im2[i] = 0 end

          -- ---------- 1) noise profile from the quietest frames ----------
          local items = {}      -- { ch = 1|2, en = energy, pw = power per bin }
          local M = math.min(400, floor(inFrames / N))
          local function readFrame(pos)
              fin:seek("set", pos * fb)
              local data = fin:read(N * fb)
              if not data or #data < N * fb then return nil end
              return { sunpack(fmtFor(N * ch), data) }
          end
          local function addItems(xa, xb, chA, chB)
              -- xa / xb: N samples each (xb may be nil)
              for i = 1, N do
                  local w = win[i]
                  local r = rev[i]
                  re[r] = w * xa[i]
                  im[r] = xb and (w * xb[i]) or 0
              end
              fft(re, im, fwi)
              local pwA, pwB, enA, enB = {}, {}, 0, 0
              for k = 0, H do
                  local j = k + 1
                  local m = (k == 0) and 1 or (N - k + 1)
                  local zr1, zi1, zr2, zi2 = re[j], im[j], re[m], im[m]
                  local ar, ai = (zr1 + zr2) * 0.5, (zi1 - zi2) * 0.5
                  local br, bi = (zi1 + zi2) * 0.5, (zr2 - zr1) * 0.5
                  local pa = ar * ar + ai * ai
                  local pb = br * br + bi * bi
                  pwA[j] = pa; enA = enA + pa
                  pwB[j] = pb; enB = enB + pb
              end
              items[#items + 1] = { c = chA, en = enA, pw = pwA }
              if xb then items[#items + 1] = { c = chB, en = enB, pw = pwB } end
          end
          for m = 0, M - 1, (mono and 2 or 1) do
              checkCancel()
              local pos = floor(m * (inFrames - N) / math.max(1, M - 1))
              if mono then
                  local pos2 = floor(math.min(m + 1, M - 1) * (inFrames - N) / math.max(1, M - 1))
                  local fa, fb2 = readFrame(pos), readFrame(pos2)
                  if fa and fb2 then addItems(fa, fb2, 1, 1) end
              else
                  local f = readFrame(pos)
                  if f then
                      local xl, xr = {}, {}
                      for i = 1, N do xl[i] = f[i * 2 - 1]; xr[i] = f[i * 2] end
                      addItems(xl, xr, 1, 2)
                  end
              end
          end
          if #items < 8 then error("The audio is too short for noise reduction") end

          local noise = {}
          local nChan = mono and 1 or 2
          for c = 1, nChan do
              local list = {}
              for _, it in ipairs(items) do
                  if it.c == c then list[#list + 1] = it end
              end
              table.sort(list, function(a, b) return a.en < b.en end)
              local take = math.max(6, floor(#list * 0.15))
              if take > #list then take = #list end
              local nz = {}
              for j = 1, H + 1 do nz[j] = 0 end
              for q = 1, take do
                  local pw = list[q].pw
                  for j = 1, H + 1 do nz[j] = nz[j] + pw[j] end
              end
              for j = 1, H + 1 do nz[j] = nz[j] / take end
              -- light smoothing across frequency
              local sm = {}
              for j = 1, H + 1 do
                  local a = nz[(j > 1) and (j - 1) or j]
                  local b = nz[(j < H + 1) and (j + 1) or j]
                  sm[j] = (a + 2 * nz[j] + b) * 0.25
              end
              noise[c] = sm
          end
          items = nil

          -- ---------- 2) filter the whole file ----------
          local nA = noise[1]
          local nB = mono and noise[1] or noise[2]
          local pcA, pcB = {}, {}
          if mono then
              pcA = {}
              pcB = pcA
          else
              pcB = {}
          end
          for j = 1, H + 1 do pcA[j] = 0; if not mono then pcB[j] = 0 end end
          local DD = 0.95
          local accA, accB = {}, {}
          local accLen = N + H
          for i = 1, accLen do accA[i] = 0; accB[i] = 0 end
          local outCh = mono and 1 or 2

          fin:seek("set", 0)
          local prevA, prevB = {}, {}
          for i = 1, H do prevA[i] = 0; prevB[i] = 0 end
          local remaining = inFrames
          local skip = H
          local emitted = 0
          local frameIdx = 0
          local invN = 1 / N
          local outT = {}

          local function readNew(n)
              -- n frames, zero-padded past the end of the file
              local a, b = {}, {}
              local data = fin:read(n * fb)
              local got = 0
              if data then got = floor(#data / fb) end
              if got > 0 then
                  local vals = { sunpack(fmtFor(got * ch), data) }
                  if mono then
                      for i = 1, got do a[i] = vals[i] end
                  else
                      for i = 1, got do a[i] = vals[i * 2 - 1]; b[i] = vals[i * 2] end
                  end
              end
              for i = got + 1, n do a[i] = 0; b[i] = 0 end
              return a, b
          end

          while emitted < inFrames do
              checkCancel()
              local xa, xb
              local step
              if mono then
                  local n1 = readNew(H)
                  local n2 = readNew(H)
                  xa, xb = {}, {}
                  for i = 1, H do xa[i] = prevA[i]; xa[H + i] = n1[i] end
                  for i = 1, H do xb[i] = n1[i]; xb[H + i] = n2[i] end
                  prevA = n2
                  step = 2 * H
              else
                  local nl, nr = readNew(H)
                  xa, xb = {}, {}
                  for i = 1, H do xa[i] = prevA[i]; xa[H + i] = nl[i] end
                  for i = 1, H do xb[i] = prevB[i]; xb[H + i] = nr[i] end
                  prevA, prevB = nl, nr
                  step = H
              end

              for i = 1, N do
                  local w = win[i]
                  local r = rev[i]
                  re[r] = w * xa[i]
                  im[r] = w * xb[i]
              end
              fft(re, im, fwi)

              for k = 0, H do
                  local j = k + 1
                  local m = (k == 0) and 1 or (N - k + 1)
                  local zr1, zi1, zr2, zi2 = re[j], im[j], re[m], im[m]
                  local ar, ai = (zr1 + zr2) * 0.5, (zi1 - zi2) * 0.5
                  local br, bi = (zi1 + zi2) * 0.5, (zr2 - zr1) * 0.5

                  local pa = ar * ar + ai * ai
                  local na = nA[j]
                  local ga = 1
                  if na > 1e-6 then
                      local gam = pa / na
                      local xi = DD * pcA[j] / na + (1 - DD) * ((gam > 1) and (gam - 1) or 0)
                      ga = xi / (xi + mu)
                      if ga < beta then ga = beta end
                      pcA[j] = ga * ga * pa
                  end

                  local pb = br * br + bi * bi
                  local nb = nB[j]
                  local gb = 1
                  if nb > 1e-6 then
                      local gam = pb / nb
                      local xi = DD * pcB[j] / nb + (1 - DD) * ((gam > 1) and (gam - 1) or 0)
                      gb = xi / (xi + mu)
                      if gb < beta then gb = beta end
                      pcB[j] = gb * gb * pb
                  end

                  local yar, yai, ybr, ybi = ga * ar, ga * ai, gb * br, gb * bi
                  re2[rev[j]] = yar - ybi
                  im2[rev[j]] = yai + ybr
                  re2[rev[m]] = yar + ybi
                  im2[rev[m]] = ybr - yai
              end
              fft(re2, im2, iwi)

              if mono then
                  -- both packed frames belong to the same channel, one hop apart
                  for i = 1, N do
                      local w = win[i] * invN
                      accA[i] = accA[i] + re2[i] * w
                      accA[H + i] = accA[H + i] + im2[i] * w
                  end
              else
                  for i = 1, N do
                      local w = win[i] * invN
                      accA[i] = accA[i] + re2[i] * w
                      accB[i] = accB[i] + im2[i] * w
                  end
              end

              -- emit `step` samples
              local emitN = step
              local o = 0
              if mono then
                  for i = 1, emitN do
                      if skip > 0 then
                          skip = skip - 1
                      elseif emitted + o < inFrames then
                          o = o + 1
                          local v = accA[i]
                          if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                          outT[o] = (v + 0.5) // 1
                      end
                  end
              else
                  for i = 1, emitN do
                      if skip > 0 then
                          skip = skip - 1
                      elseif emitted + o < inFrames then
                          local v = accA[i]
                          if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
                          local v2 = accB[i]
                          if v2 > 32767 then v2 = 32767 elseif v2 < -32768 then v2 = -32768 end
                          outT[o * 2 + 1] = (v + 0.5) // 1
                          outT[o * 2 + 2] = (v2 + 0.5) // 1
                          o = o + 1
                      end
                  end
              end
              if o > 0 then
                  fout:write(spack(fmtFor(o * outCh), tunpack(outT, 1, o * outCh)))
                  emitted = emitted + o
              end
              -- shift the overlap buffers
              for i = 1, accLen - emitN do
                  accA[i] = accA[i + emitN]
                  accB[i] = accB[i + emitN]
              end
              for i = accLen - emitN + 1, accLen do accA[i] = 0; accB[i] = 0 end

              frameIdx = frameIdx + 1
              if onProgress and frameIdx % 32 == 0 then onProgress(emitted * 100 / inFrames) end
          end
          if emitted <= 0 then error("The noise could not be reduced for this audio") end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
  end

  -- Voice Changer: pitch-synchronous overlap-add (PSOLA).
  -- pitchSemi changes how high or low the voice is, formSemi changes the size of the "throat"
  -- (formants) independently, so a man can sound like a woman without sounding like a chipmunk.
  -- monoHz > 0 makes the voice a flat robot tone, vibDepth/vibHz add a wobble.
  local function voiceChangePcm(inPath, outPath, ch, rate, pitchSemi, formSemi, monoHz, vibDepth, vibHz, onProgress)
      local floor, sqrt, sin, cos, pi, abs = math.floor, math.sqrt, math.sin, math.cos, math.pi, math.abs
      local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
      local fb = 2 * ch
      local fin = assert(io.open(inPath, "rb"))
      local fout = assert(io.open(outPath, "wb"))
      pcall(function() fout:setvbuf("full", 65536) end)
      local fmtCache = {}
      local function fmtFor(n)
          local f = fmtCache[n]
          if f == nil then
              f = "<" .. srep("h", n)
              fmtCache[n] = f
          end
          return f
      end
      local ok, err = pcall(function()
          local inFrames = floor(fin:seek("end") / fb)
          if inFrames < rate then error("The audio is too short for the voice changer") end
          local pf0 = 2 ^ (pitchSemi / 12)
          local ff = 2 ^ (formSemi / 12)

          -- reads `count` frames starting at `start`, returns mono mix (zero outside the file)
          local function monoAt(start, count)
              local t = {}
              for i = 1, count do t[i] = 0 end
              local from, skip = start, 0
              if from < 0 then skip = -from; from = 0 end
              local take = math.min(count - skip, inFrames - from)
              if take <= 0 then return t end
              fin:seek("set", from * fb)
              local data = fin:read(take * fb)
              if not data then return t end
              local got = floor(#data / fb)
              if got <= 0 then return t end
              local vals = { sunpack(fmtFor(got * ch), data) }
              if ch == 1 then
                  for i = 1, got do t[skip + i] = vals[i] end
              else
                  for i = 1, got do t[skip + i] = (vals[i * 2 - 1] + vals[i * 2]) * 0.5 end
              end
              return t
          end

          -- ---------- 1) pitch analysis on a small (about 8 kHz) mono copy ----------
          local Dd = math.max(1, floor(rate / 8000 + 0.5))
          local rateD = rate / Dd
          local nD = floor(inFrames / Dd)
          local d = {}
          do
              local blockFrames = Dd * 4096
              local pos, di = 0, 0
              fin:seek("set", 0)
              while pos < inFrames do
                  checkCancel()
                  local n = math.min(blockFrames, inFrames - pos)
                  local data = fin:read(n * fb)
                  if not data then break end
                  local got = floor(#data / fb)
                  if got <= 0 then break end
                  local vals = { sunpack(fmtFor(got * ch), data) }
                  local cnt = floor(got / Dd)
                  if ch == 1 then
                      for q = 0, cnt - 1 do
                          local s = 0
                          local b = q * Dd
                          for i = 1, Dd do s = s + vals[b + i] end
                          di = di + 1
                          d[di] = s / Dd
                      end
                  else
                      for q = 0, cnt - 1 do
                          local s = 0
                          local b = q * Dd * 2
                          for i = 1, Dd * 2 do s = s + vals[b + i] end
                          di = di + 1
                          d[di] = s / (Dd * 2)
                      end
                  end
                  pos = pos + got
                  if onProgress then onProgress(pos * 12 / inFrames) end
              end
              nD = di
          end

          local hA = math.max(1, floor(rateD * 0.010 + 0.5))        -- analysis hop (10 ms)
          local Wd = floor(rateD * 0.030 + 0.5)                      -- analysis window (30 ms)
          local lagMin = math.max(2, floor(rateD / 800))
          local lagMax = math.min(floor(rateD / 65), Wd * 2)
          local nFr = floor(nD / hA)
          local trackLag, trackVoiced = {}, {}
          local sil = 0
          do
              -- silence threshold from the loudest part
              local mx = 0
              for i = 1, nD, 16 do local a = abs(d[i]); if a > mx then mx = a end end
              sil = (mx * 0.02) ^ 2
          end
          local r = {}
          local K = 5
          local candLag, candR, loudF = {}, {}, {}
          for fi = 0, nFr - 1 do
              if fi % 64 == 0 then checkCancel() end
              local s = fi * hA - floor(Wd / 2)     -- 0-based start in d
              local cl, cr = {}, {}
              local loud = false
              if s >= 0 and s + Wd + lagMax <= nD then
                  local e0 = 0
                  for i = 1, Wd do local v = d[s + i]; e0 = e0 + v * v end
                  if e0 / Wd > sil then
                      loud = true
                      local eT = 0
                      for i = 1, Wd do local v = d[s + lagMin + i]; eT = eT + v * v end
                      for tau = lagMin, lagMax + 1 do
                          local sum = 0
                          local base = s + tau
                          for i = 1, Wd, 2 do sum = sum + d[s + i] * d[base + i] end
                          sum = sum * 2
                          local den = e0 * eT
                          local rv = 0
                          if den > 1e-9 then rv = sum / sqrt(den) end
                          r[tau] = rv
                          local o, nw = d[base + 1], d[base + Wd + 1]
                          if nw ~= nil then eT = eT - o * o + nw * nw end
                          if eT < 0 then eT = 0 end
                      end
                      -- every clear peak is a possible period; the best few are kept
                      local peaks = {}
                      for tau = lagMin + 1, lagMax do
                          local rv = r[tau]
                          if rv > 0.30 and rv >= r[tau - 1] and rv >= r[tau + 1] then
                              local a, b, c = r[tau - 1], rv, r[tau + 1]
                              local den = a - 2 * b + c
                              local frac = 0
                              if den < -1e-9 then frac = 0.5 * (a - c) / den end
                              if frac > 1 then frac = 1 elseif frac < -1 then frac = -1 end
                              peaks[#peaks + 1] = { tau + frac, rv }
                          end
                      end
                      -- a peak at 2, 3, 4 ... times a shorter period that is almost as strong is only an echo of it
                      for _, pk in ipairs(peaks) do
                          local adj = pk[2]
                          for _, other in ipairs(peaks) do
                              if other[1] < pk[1] and other[2] >= 0.8 * pk[2] then
                                  local ratio = pk[1] / other[1]
                                  local m = floor(ratio + 0.5)
                                  if m >= 2 and m <= 5 and abs(ratio - m) < 0.06 * m then adj = pk[2] - 0.25; break end
                              end
                          end
                          pk[2] = adj
                      end
                      table.sort(peaks, function(x, y) return x[2] > y[2] end)
                      for q = 1, math.min(K, #peaks) do
                          cl[q] = peaks[q][1]
                          cr[q] = peaks[q][2]
                      end
                  end
              end
              candLag[fi + 1], candR[fi + 1], loudF[fi + 1] = cl, cr, loud
          end

          -- The best pitch path through the whole file (Viterbi): a period is only chosen when it fits the
          -- neighbouring frames, so a single wrong frame can no longer make the pitch jump.
          do
              local log2 = function(x) return math.log(x) / math.log(2) end
              local octJump, vuCost, octCost, uvThr = 0.85, 0.18, 0.015, 0.40
              local score, back = {}, {}
              for fi = 1, nFr do
                  if fi % 256 == 0 then checkCancel() end
                  local cl, cr = candLag[fi], candR[fi]
                  local nc = #cl
                  local uvS = loudF[fi] and uvThr or 3.0
                  local sc, bk = {}, {}
                  if fi == 1 then
                      sc[1] = uvS
                      bk[1] = 0
                      for q = 1, nc do sc[q + 1] = cr[q] - octCost * log2(cl[q]); bk[q + 1] = 0 end
                  else
                      local pl = candLag[fi - 1]
                      local pn = #pl
                      local ps = score[fi - 1]
                      -- unvoiced now: from unvoiced for free, from a voiced state with a cost
                      local best, bi = ps[1], 1
                      for q = 1, pn do
                          local v = ps[q + 1] - vuCost
                          if v > best then best = v; bi = q + 1 end
                      end
                      sc[1] = best + uvS
                      bk[1] = bi
                      for q = 1, nc do
                          local loc = cr[q] - octCost * log2(cl[q])
                          local bestV, bestI = ps[1] - vuCost, 1
                          for p = 1, pn do
                              local v = ps[p + 1] - octJump * abs(log2(cl[q] / pl[p]))
                              if v > bestV then bestV = v; bestI = p + 1 end
                          end
                          sc[q + 1] = bestV + loc
                          bk[q + 1] = bestI
                      end
                  end
                  score[fi], back[fi] = sc, bk
              end
              local bestState, bestScore = 1, score[nFr][1]
              for q = 2, #score[nFr] do
                  if score[nFr][q] > bestScore then bestScore = score[nFr][q]; bestState = q end
              end
              local state = bestState
              for fi = nFr, 1, -1 do
                  if state > 1 then
                      trackVoiced[fi] = true
                      trackLag[fi] = candLag[fi][state - 1]
                  else
                      trackVoiced[fi] = false
                      trackLag[fi] = 0
                  end
                  state = back[fi][state] or 1
              end
          end
          -- clean the voiced / unvoiced decision (single odd frames) and smooth the pitch
          for fi = 2, nFr - 1 do
              local a, b, c = trackVoiced[fi - 1], trackVoiced[fi], trackVoiced[fi + 1]
              if b and (not a) and (not c) then trackVoiced[fi] = false; trackLag[fi] = 0 end
              if (not b) and a and c then
                  trackVoiced[fi] = true
                  trackLag[fi] = (trackLag[fi - 1] + trackLag[fi + 1]) * 0.5
              end
          end
          do
              local fi = 1
              while fi <= nFr do
                  if (not trackVoiced[fi]) and fi > 1 and trackVoiced[fi - 1] then
                      local gapEnd = fi
                      while gapEnd <= nFr and not trackVoiced[gapEnd] do gapEnd = gapEnd + 1 end
                      if gapEnd <= nFr and gapEnd - fi <= 5 then
                          local a, b = trackLag[fi - 1], trackLag[gapEnd]
                          local span = gapEnd - fi + 1
                          if abs(math.log(a / b)) < 0.3 then
                              for q = fi, gapEnd - 1 do
                                  trackVoiced[q] = true
                                  trackLag[q] = a + (b - a) * (q - fi + 1) / span
                              end
                          end
                      end
                      fi = gapEnd
                  else
                      fi = fi + 1
                  end
              end
          end
          do
              local sm = {}
              for fi = 1, nFr do
                  if trackVoiced[fi] then
                      local list = {}
                      for q = fi - 2, fi + 2 do
                          if trackVoiced[q] then list[#list + 1] = trackLag[q] end
                      end
                      table.sort(list)
                      sm[fi] = list[floor((#list + 1) / 2)]
                  else
                      sm[fi] = 0
                  end
              end
              trackLag = sm
          end
          if onProgress then onProgress(30) end

          -- ---------- 2) pitch marks (one per voice period, aligned to the waveform) ----------
          local mPos, mPer, mVoi = {}, {}, {}
          local nM = 0
          local function lagAt(t)            -- period in frames of the full-rate signal at time t, 0 if unvoiced
              local fi = floor(t / (hA * Dd)) + 1
              if fi < 1 then fi = 1 elseif fi > nFr then fi = nFr end
              if trackVoiced[fi] then return trackLag[fi] * Dd end
              return 0
          end
          local Uper = floor(rate * 0.010 + 0.5)
          local smLen = math.max(3, floor(rate / 1500))
          local function peakNear(center, halfWin, polarity)
              local from = center - halfWin - smLen
              local cnt = 2 * halfWin + 2 * smLen + 1
              local seg = monoAt(from, cnt)
              local run = 0
              for i = 1, smLen do run = run + seg[i] end
              local bestV, bestI = nil, halfWin + 1
              for i = 0, 2 * halfWin do
                  -- moving average of smLen samples centred on position i + smLen/2
                  if i > 0 then run = run - seg[i] + seg[i + smLen] end
                  local v = run * polarity
                  if bestV == nil or v > bestV then bestV = v; bestI = i end
              end
              return from + bestI + floor(smLen / 2), bestV
          end
          local t = 0
          local lastVoiced = false
          local pol = 1
          local lastPos = -1
          while t < inFrames do
              if nM % 256 == 0 then
                  checkCancel()
                  if onProgress then onProgress(30 + 20 * t / inFrames) end
              end
              local P = lagAt(t)
              if P > 0 then
                  local pos
                  if not lastVoiced or lastPos < 0 then
                      -- first mark of a voiced stretch: strongest peak in the first period
                      local halfWin = floor(P / 2)
                      local pp, vpos = peakNear(floor(t + P / 2), halfWin, 1)
                      local pn, vneg = peakNear(floor(t + P / 2), halfWin, -1)
                      if (vneg or 0) > (vpos or 0) then pol = -1; pos = pn else pol = 1; pos = pp end
                  else
                      local cand = lastPos + P
                      pos = peakNear(floor(cand), math.max(2, floor(P / 5)), pol)
                      if pos <= lastPos + P * 0.6 then pos = floor(lastPos + P) end
                  end
                  nM = nM + 1
                  mPos[nM], mPer[nM], mVoi[nM] = pos, P, true
                  lastPos = pos
                  lastVoiced = true
                  t = pos
              else
                  nM = nM + 1
                  mPos[nM], mPer[nM], mVoi[nM] = floor(t), Uper, false
                  lastVoiced = false
                  lastPos = floor(t)
                  t = t + Uper
              end
              if t <= lastPos then t = lastPos + 1 end
          end
          d = nil
          if nM < 4 then error("The voice changer could not analyse this audio") end
          for q = 1, nM do
              if mVoi[q] then
                  local a = (q > 1 and mVoi[q - 1]) and (mPos[q] - mPos[q - 1]) or nil
                  local b = (q < nM and mVoi[q + 1]) and (mPos[q + 1] - mPos[q]) or nil
                  local per = nil
                  if a and b then per = (a + b) * 0.5 elseif a then per = a elseif b then per = b end
                  if per and per > rate / 900 and per < rate / 50 and abs(per - mPer[q]) < mPer[q] * 0.35 then
                      mPer[q] = per
                  end
              end
          end
          -- Stabilise the period track before PSOLA synthesis. A single bad pitch mark can
          -- otherwise create a brief rough/crackling sound, especially with strong gender shifts.
          do
              local stable = {}
              for q = 1, nM do
                  if mVoi[q] then
                      local near = {}
                      for k = math.max(1, q - 2), math.min(nM, q + 2) do
                          if mVoi[k] and mPer[k] and mPer[k] > 0 then
                              near[#near + 1] = mPer[k]
                          end
                      end
                      if #near > 0 then
                          table.sort(near)
                          local med = near[(#near + 1) // 2]
                          stable[q] = mPer[q] * 0.30 + med * 0.70
                      end
                  end
              end
              for q = 1, nM do
                  if stable[q] then mPer[q] = stable[q] end
              end
          end
          -- how far (in frames) every unvoiced mark is from the nearest voiced one: near a voiced stretch the
          -- pitch change is faded out slowly instead of stopping at once
          local mDist = {}
          do
              local INF = 1e9
              local lastV = nil
              for q = 1, nM do
                  if mVoi[q] then lastV = mPos[q]; mDist[q] = 0
                  else mDist[q] = lastV and (mPos[q] - lastV) or INF end
              end
              local nextV = nil
              for q = nM, 1, -1 do
                  if mVoi[q] then nextV = mPos[q]
                  elseif nextV then
                      local dd = nextV - mPos[q]
                      if dd < mDist[q] then mDist[q] = dd end
                  end
              end
          end
          local rampFrames = rate * 0.08
          if onProgress then onProgress(50) end

          -- ---------- 3) synthesis ----------
          local BLK = 32768
          local MARG = 8192
          local CAP = BLK + 2 * MARG
          local acc, wacc = {}, {}
          for c = 1, ch do
              acc[c] = {}
              for i = 1, CAP do acc[c][i] = 0 end
          end
          for i = 1, CAP do wacc[i] = 0 end
          local base = 0
          local outT = 0.0
          local jIdx = 1
          local outT2 = {}
          local writtenFrames = 0
          -- Keep the synthesis period continuous between adjacent pitch marks.
          -- This prevents brief octave/period jumps from becoming audible as crackle.
          local previousTs = nil
          local previousVoiced = false

          -- sliding window over the input (all channels)
          local WINLEN = 24576
          local ws, wGot = 0, 0
          local wv = {}
          local function loadWindow(start)
              ws = start
              local from, skip = start, 0
              if from < 0 then skip = -from; from = 0 end
              wv = {}
              wGot = 0
              fin:seek("set", from * fb)
              local data = fin:read(math.max(0, WINLEN - skip) * fb)
              if data then
                  local got = floor(#data / fb)
                  if got > 0 then
                      local vals = { sunpack(fmtFor(got * ch), data) }
                      for i = 1, got * ch do wv[skip * ch + i] = vals[i] end
                      wGot = skip + got
                  end
              end
          end
          loadWindow(0)

          local function flush(n)
              -- n finished frames: normalise and write them
              local cnt = 0
              for i = 1, n do
                  if base + i - 1 >= inFrames then break end
                  cnt = cnt + 1
              end
              if cnt > 0 then
                  for i = 1, cnt do
                      local w = wacc[i]
                      local inv = (w > 0.02) and (1 / w) or 0
                      for c = 1, ch do
                          local v = acc[c][i] * inv
                          -- Smooth soft-knee limiting prevents hard PCM clipping, which can
                          -- sound like crackling after strong pitch/formant changes.
                          local av = abs(v)
                          if av > 25000 then
                              local limited = 25000 + 7000 * (1 - math.exp(-(av - 25000) / 7000))
                              v = (v < 0) and -limited or limited
                          end
                          if v > 32760 then v = 32760 elseif v < -32760 then v = -32760 end
                          outT2[(i - 1) * ch + c] = (v + 0.5) // 1
                      end
                  end
                  fout:write(spack(fmtFor(cnt * ch), tunpack(outT2, 1, cnt * ch)))
                  writtenFrames = writtenFrames + cnt
              end
              for c = 1, ch do
                  local a = acc[c]
                  for i = 1, CAP - n do a[i] = a[i + n] end
                  for i = CAP - n + 1, CAP do a[i] = 0 end
              end
              for i = 1, CAP - n do wacc[i] = wacc[i + n] end
              for i = CAP - n + 1, CAP do wacc[i] = 0 end
              base = base + n
          end

          local iter = 0
          while outT < inFrames + 2 * rate * 0.01 do
              iter = iter + 1
              if iter % 256 == 0 then
                  checkCancel()
                  if onProgress then onProgress(50 + 50 * outT / inFrames) end
              end
              -- Find the nearest source mark for phase alignment, but interpolate the
              -- period between neighbouring voiced marks. Using a stepped period here
              -- can make the pitch audibly wobble or crackle at frame boundaries.
              while jIdx < nM and abs(mPos[jIdx + 1] - outT) <= abs(mPos[jIdx] - outT) do jIdx = jIdx + 1 end
              local Pa, voiced, cpos = mPer[jIdx], mVoi[jIdx], mPos[jIdx]
              local nextIdx = math.min(nM, jIdx + 1)
              if voiced and nextIdx ~= jIdx and mVoi[nextIdx] then
                  local span = mPos[nextIdx] - mPos[jIdx]
                  if span > 0 then
                      local a = (outT - mPos[jIdx]) / span
                      if a < 0 then a = 0 elseif a > 1 then a = 1 end
                      Pa = Pa + (mPer[nextIdx] - Pa) * a
                  end
              end
              local Ts = Pa
              if (not voiced) and (monoHz == nil or monoHz <= 0) and mDist[jIdx] < rampFrames then
                  local w = 1 - mDist[jIdx] / rampFrames
                  Ts = Pa / (pf0 ^ w)
              end
              if voiced then
                  if monoHz ~= nil and monoHz > 0 then
                      Ts = rate / monoHz
                  else
                      local pf = pf0
                      if vibDepth ~= nil and vibDepth > 0 then
                          pf = pf * 2 ^ (vibDepth * sin(2 * pi * vibHz * outT / rate) / 12)
                      end
                      Ts = Pa / pf
                  end
                  -- Limit period movement from one synthesis grain to the next.
                  -- The 12% bound still follows natural intonation, but rejects sudden
                  -- pitch-tracker mistakes that create the metallic/crackling sound.
                  if previousVoiced and previousTs then
                      local maxStep = previousTs * 0.12
                      if Ts > previousTs + maxStep then Ts = previousTs + maxStep
                      elseif Ts < previousTs - maxStep then Ts = previousTs - maxStep end
                  end
                  previousTs, previousVoiced = Ts, true
              else
                  previousTs, previousVoiced = nil, false
              end
              if Ts < rate / 1200 then Ts = rate / 1200 end
              if Ts > rate / 40 then Ts = rate / 40 end

              local ratio = Pa / Ts      -- real pitch ratio at this grain
              local Lin = floor(2 * Pa * math.max(1, ff / ratio) + 0.5)
              if not voiced then Lin = 2 * Pa end
              if Lin > 6000 then Lin = 6000 end
              local Lout = floor(Lin / ff + 0.5)
              if Lout < 8 then Lout = 8 end
              if Lout > 2 * MARG - 64 then Lout = 2 * MARG - 64 end

              -- make sure the input window holds the grain
              local a0 = cpos - floor(Lin / 2)
              if a0 < ws or a0 + Lin + 2 > ws + WINLEN then loadWindow(math.max(0, a0 - 2048)) end

              local oStart = floor(outT + 0.5) - floor(Lout / 2) - base     -- 0-based index inside acc
              if oStart + Lout < CAP and oStart + Lout > 0 then
                  local step = Lin / Lout
                  local q0 = 0
                  if oStart < 0 then q0 = -oStart end       -- the first grain may start before the file does
                  for q = q0, Lout - 1 do
                      local wq = 0.5 - 0.5 * cos(2 * pi * (q + 0.5) / Lout)
                      local ip = a0 + q * step
                      local i0 = floor(ip)
                      local fr = ip - i0
                      local rel = i0 - ws
                      local oi = oStart + q + 1
                      wacc[oi] = wacc[oi] + wq
                      if rel >= 0 and rel + 1 < wGot then
                          local b1 = rel * ch
                          for c = 1, ch do
                              local x0 = wv[b1 + c]
                              local x1 = wv[b1 + ch + c]
                              local a = acc[c]
                              a[oi] = a[oi] + (x0 + (x1 - x0) * fr) * wq
                          end
                      end
                  end
              end
              outT = outT + Ts

              if outT - MARG > base + BLK then flush(BLK) end
          end
          -- write what is left
          while writtenFrames < inFrames do
              local n = math.min(BLK, inFrames - writtenFrames)
              flush(n)
          end
          if writtenFrames <= 0 then error("The voice could not be changed for this audio") end
      end)
      pcall(function() fin:close() end)
      pcall(function() fout:close() end)
      if not ok then error(err, 0) end
  end

      local tmpOut = pcmFile .. ".out"
      local ok, err = pcall(function()
        -- 1) Decode to a temporary PCM file on disk (keeps memory usage low)
        local ex = MediaExtractor()
        ex.setDataSource(inPath)
        local track, fmt, mime = -1, nil, nil
        for i = 0, ex.getTrackCount() - 1 do
          local f = ex.getTrackFormat(i)
          local m = tostring(f.getString(MediaFormat.KEY_MIME))
          if string.sub(m, 1, 6) == "audio/" then track = i; fmt = f; mime = m; break end
        end
        if track < 0 then error("No audio track found in this file") end
        ex.selectTrack(track)

        local rate = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        local srcCh = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        -- A mono recording is turned into stereo (same sound in both ears) so that
        -- the echo can bounce left and right and the reverb can open up in stereo.
        local function outCh()
          if upmix and srcCh == 1 then return 2 end
          return srcCh
        end
        local ch = outCh()

        local codec = MediaCodec.createDecoderByType(mime)
        codec.configure(fmt, nil, nil, 0)
        codec.start()

        local info = MediaCodec.BufferInfo()
        local pcmOut = BufferedOutputStream(FileOutputStream(pcmFile), 65536)
        local written = 0
        local chunk, chunkCap = nil, 0
        local eosIn, eosOut = false, false

        while not eosOut do
          if not eosIn then
            local idx = codec.dequeueInputBuffer(10000)
            if idx >= 0 then
              local buf = codec.getInputBuffer(idx)
              local n = ex.readSampleData(buf, 0)
              if n < 0 then
                codec.queueInputBuffer(idx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                eosIn = true
              else
                codec.queueInputBuffer(idx, 0, n, ex.getSampleTime(), 0)
                ex.advance()
              end
            end
          end
          local oidx = codec.dequeueOutputBuffer(info, 10000)
          if oidx >= 0 then
            local ob = codec.getOutputBuffer(oidx)
            local size = info.size
            if size > 0 then
              if chunk == nil or chunkCap < size then
                chunk = Array.newInstance(byteType, size)
                chunkCap = size
              end
              ob.position(info.offset)
              ob.get(chunk, 0, size)
              pcmOut.write(chunk, 0, size)
              written = written + size
            end
            codec.releaseOutputBuffer(oidx, false)
            if math.floor(info.flags / 4) % 2 == 1 then eosOut = true end
            if maxSeconds > 0 and written >= rate * srcCh * 2 * maxSeconds then eosOut = true end
          elseif oidx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED then
            local nf = codec.getOutputFormat()
            rate = nf.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            srcCh = nf.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            ch = outCh()
          end
        end
        codec.stop(); codec.release(); ex.release()
        pcmOut.close()

        -- Noise Reducer: remove the background noise first, so the other effects do not make it louder
        if nrMu ~= nil and nrMu > 0 then
          local nrPath = pcmFile .. ".nr"
          local showN = makeAnnouncer("Reducing the noise: ")
          local okN, errN = pcall(function()
            noiseReducePcm(pcmFile, nrPath, srcCh, rate, nrMu, nrBeta, function(p) showN(p) end)
          end)
          if not okN then
            pcall(function() File(nrPath).delete() end)
            error(errN, 0)
          end
          File(pcmFile).delete()
          File(nrPath).renameTo(File(pcmFile))
          written = File(pcmFile).length()
        end

        -- Voice Changer: pitch and voice size
        if vcOn == 1 then
          local vcPath = pcmFile .. ".vc"
          local showV = makeAnnouncer("Changing the voice: ")
          local okV, errV = pcall(function()
            voiceChangePcm(pcmFile, vcPath, srcCh, rate, vcPitch, vcForm, vcMono, vcVibD, vcVibHz, function(p) showV(p) end)
          end)
          if not okV then
            pcall(function() File(vcPath).delete() end)
            error(errV, 0)
          end
          File(pcmFile).delete()
          File(vcPath).renameTo(File(pcmFile))
          written = File(pcmFile).length()
        end

        -- Scale Change: move the key without changing the speed
        if scaleSemis ~= nil and scaleSemis ~= 0 then
          local r = 2 ^ (scaleSemis / 12)
          local stPath = pcmFile .. ".st"
          local scPath = pcmFile .. ".sc"
          local show = makeAnnouncer("Changing the scale: ")
          local okS, errS = pcall(function()
            wsolaStretchPcm(pcmFile, stPath, srcCh, rate, r, function(p) show(p * 0.8) end)
            resamplePcmFile(stPath, scPath, srcCh, r, function(p) show(80 + p * 0.2) end)
          end)
          pcall(function() File(stPath).delete() end)
          if not okS then
            pcall(function() File(scPath).delete() end)
            error(errS, 0)
          end
          File(pcmFile).delete()
          File(scPath).renameTo(File(pcmFile))
          written = File(pcmFile).length()
        end

        -- 2) Apply echo and reverb block by block
        -- When only noise reduction, voice changer or scale change is used, nothing has to be calculated
        -- per sample: the slow loop is skipped and the file is saved straight away (mono stays mono).
        local passthrough = (toneIdx == 1) and count == 0 and revPct == 0 and panMode == 1
        if passthrough then ch = srcCh end
        local dup = (srcCh == 1 and ch == 2)
        local frames = math.floor(written / (2 * srcCh))
        local len = frames * ch
        local D = math.floor(delayMs * rate / 1000 + 0.5) * ch     -- exactly the chosen delay, in whole samples

        -- repeats that are quieter than -70 dB cannot be heard, so they are not calculated (saves time)
        do
          local gEcho = volPct / 100
          while count > 1 and gEcho ^ count < 0.0003 do count = count - 1 end
        end

        -- ---------- Echo setup ----------
        -- Every repeat is a little quieter AND a little darker than the one before
        -- (like a real room or tape echo). With stereo audio the repeats alternate
        -- between left and right (ping-pong).
        local g = volPct / 100
        local gk = {}        -- gk[channel][k] = gain of repeat k
        local tapLA = {}     -- tapLA[k] = low-pass coefficient of repeat k
        local tapSt = {}     -- tapSt[channel][k] = low-pass state
        for k = 1, count do
          local fc = math.max(1500, 5200 * (0.86 ^ (k - 1)))
          tapLA[k] = 1 - math.exp(-2 * math.pi * fc / rate)
        end
        for c = 0, ch - 1 do
          gk[c] = {}
          tapSt[c] = {}
          for k = 1, count do
            local pan = 1
            if ch == 2 then
              local odd = (k % 2 == 1)
              if (c == 0) == odd then pan = 0.95 else pan = 0.4 end
            end
            gk[c][k] = (g ^ k) * pan
            tapSt[c][k] = 0
          end
        end

        -- ---------- Reverb setup ----------
        -- Schroeder/Freeverb style: pre-delay, 6 damped comb filters (decay time is
        -- matched to the room), 3 all-pass filters, bass removed from the reverb
        -- send so the voice stays clear, and a smooth fade at the end of the tail.
        local NC = 8
        local rv = nil
        local tail, fadeLen = 0, 0
        local damp, mix = 0.25, 0
        local aHP, pdN = 0, 1
        local erOn, erD, erMix, erMaxS = false, {}, 0, 0
        local RVX = { wlpA = 0, wobSize = 0, wobBase = 0, wobDepth = 0, wobInc = 0 }
        if revPct > 0 then
          local room = ROOMS[roomIdx] or ROOMS[2]
          local rvt = REV_TYPES[revTypeIdx] or REV_TYPES[1]
          local rt = room.rt * rvt.rtMul
          local preSec = room.pre
          if revDelayMs ~= nil and revDelayMs >= 0 then preSec = revDelayMs / 1000 end
          damp = rvt.damp or room.damp
          RVX.wlpA = 1 - math.exp(-2 * math.pi * math.min(rvt.wetLP or 9500, rate * 0.45) / rate)
          if rvt.wobble then
            local sr = rate / 44100
            RVX.wobBase = 70 * sr
            RVX.wobDepth = (rvt.wobDepth or 60) * sr
            RVX.wobSize = math.floor(200 * sr) + 8
            RVX.wobInc = 2 * math.pi * (rvt.wobRate or 0.6) / rate
          end
          mix = revPct / 100 * (revVol or 100) / 100   -- Reverb Level x Reverb Volume
          tail = math.floor(rate * (rt + preSec)) * ch
          fadeLen = math.floor(tail * 0.4)
          aHP = 1 - math.exp(-2 * math.pi * 150 / rate)
          pdN = math.max(1, math.floor(rate * preSec))
          local WET = 0.7
          local cd = { 1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617 }
          local ad = { 556, 441, 341, 225 }
          local sc = (rate / 44100) * room.scale * rvt.scaleMul
          rv = {}
          for c = 0, ch - 1 do
            local st = { cb = {}, csz = {}, cst = {}, cfb = {}, cig = {}, ab = {}, asz = {},
                         lp = 0, pd = {}, wl = 0, wl2 = 0, wb = {}, wp = 1, ph = c * 1.5 }
            for q = 1, pdN do st.pd[q] = 0 end
            for q = 1, RVX.wobSize do st.wb[q] = 0 end
            for m = 1, NC do
              local size = math.floor((cd[m] + c * 23) * sc)
              if size < 1 then size = 1 end
              local buf = {}
              for q = 1, size do buf[q] = 0 end
              local fbm = 10 ^ (-3 * size / (rate * rt))
              st.cb[m] = buf
              st.csz[m] = size
              st.cst[m] = 0
              st.cfb[m] = fbm
              st.cig[m] = WET * math.sqrt((1 - fbm * fbm) / NC)
            end
            for m = 1, 4 do
              local size = math.floor((ad[m] + c * 23) * (rate / 44100))
              if size < 1 then size = 1 end
              local buf = {}
              for q = 1, size do buf[q] = 0 end
              st.ab[m] = buf
              st.asz[m] = size
            end
            rv[c] = st
          end

          -- early reflections: four quick bounces before the tail, different in each ear
          erOn = true
          local sc2 = math.min(1.6, math.max(0.6, room.scale * rvt.scaleMul))
          local baseMs = { 7, 13, 19, 29 }
          for c = 0, ch - 1 do
            erD[c] = {}
            for m = 1, 4 do
              local ms = baseMs[m] * sc2 + c * (1.7 + m * 0.9)
              erD[c][m] = math.max(1, math.floor(ms * rate / 1000)) * ch
              if erD[c][m] > erMaxS then erMaxS = erD[c][m] end
            end
          end
          erMix = math.min(0.5, mix * 0.5)
        end

        -- ---------- Voice Enhancer setup ----------
        local NS = 0
        local B0, B1, B2, A1, A2 = {}, {}, {}, {}, {}
        local Z1, Z2 = {}, {}
        local SAT, OUTG = 0, 1
        local hasComp, CTHR, CEX, CA, CR = false, 1, 0, 0, 0
        local hasDe, DB0, DB1, DB2, DA1, DA2, DTHR, DEX, SA, SR = false, 0, 0, 0, 0, 0, 1, 0.5, 0, 0
        local hz1, hz2, sEnv, cEnv = {}, {}, {}, {}

        local eqList = {}
        local trimDb, satAmt, makeDb = 0, 0, 0
        local compSpec, compAmt, deSpec = nil, 1, nil

        -- adds one preset to the filter chain at the chosen strength
        local function addPreset(pre, id, amt)
          local base = #eqList
          for _, e in ipairs(pre.eq) do eqList[#eqList + 1] = { e[1], e[2], e[3], e[4] } end
          local t = pre.trim or 0
          local sa = pre.sat or 0
          if id == 2 then
            eqList[base + 2][3] = amt            -- bass shelf gain in dB
            t = -0.43 * amt
          elseif id == 6 then
            eqList[base + 3][3] = amt            -- treble shelf gain in dB
            t = -0.5 * amt
          else
            for k = base + 1, #eqList do
              local e = eqList[k]
              if e[1] ~= "hp" then e[3] = e[3] * amt end
            end
            sa = sa * amt
            t = t * amt
          end
          if id == 10 then
            eqList[base + 1][2] = 100 + 200 * amt                     -- low cut: 180 Hz to 500 Hz
            eqList[base + 2][2] = math.max(3000, 9000 - 3000 * amt)   -- top cut: 7800 Hz to 3000 Hz
          end
          trimDb = trimDb + t
          satAmt = satAmt + sa
          if pre.comp ~= nil then
            compSpec = pre.comp
            compAmt = 1
            if id ~= 2 and id ~= 6 then compAmt = amt end
            makeDb = pre.comp.make
          end
          if pre.deess ~= nil then deSpec = pre.deess end
        end

        local tone = TONES[toneIdx]
        local toneOn = (tone ~= nil)
        if tone ~= nil then addPreset(tone, toneIdx, toneVal or 1) end

        if toneOn then
          for _, e in ipairs(eqList) do
            if e[2] < rate * 0.45 then
              NS = NS + 1
              B0[NS], B1[NS], B2[NS], A1[NS], A2[NS] = biquad(e[1], e[2], e[3], e[4], rate)
            end
          end
          if compSpec ~= nil then
            local cp = compSpec
            hasComp = true
            CTHR = cp.thr * 32768
            CEX = 1 / (1 + (cp.ratio - 1) * compAmt) - 1
            CA = 1 - math.exp(-1 / (cp.att / 1000 * rate))
            CR = 1 - math.exp(-1 / (cp.rel / 1000 * rate))
          end
          if deSpec ~= nil and deSpec.f < rate * 0.45 then
            local d = deSpec
            hasDe = true
            DB0, DB1, DB2, DA1, DA2 = biquad("hp", d.f, 0, 0.7071, rate)
            DTHR = d.thr * 32768
            DEX = d.amt
            SA = 1 - math.exp(-1 / (0.001 * rate))
            SR = 1 - math.exp(-1 / (0.04 * rate))
          end
          SAT = satAmt
          OUTG = 10 ^ ((makeDb + trimDb) / 20)
          for c = 0, ch - 1 do
            Z1[c] = {}
            Z2[c] = {}
            for q = 1, NS do Z1[c][q] = 0; Z2[c][q] = 0 end
            hz1[c] = 0; hz2[c] = 0; sEnv[c] = 0; cEnv[c] = 0
          end
        end

        -- ---------- Clean send for echo and reverb ----------
        -- The echo repeats and the reverb are fed from a cleaned copy of the voice: low rumble
        -- removed, the harsh top cut and the sharp "s" sounds softened. The voice you hear
        -- directly is not touched. This keeps long echoes and big reverbs smooth, not hissy.
        local sendOn = (count > 0) or (rv ~= nil)
        local sxB0, sxB1, sxB2, sxA1, sxA2 = {}, {}, {}, {}, {}
        local sxz1, sxz2 = {}, {}
        local sdB0, sdB1, sdB2, sdA1, sdA2 = 0, 0, 0, 0, 0
        local sdz1, sdz2, sdEnv, fEnv = {}, {}, {}, {}
        local DSA = 1 - math.exp(-1 / (0.0008 * rate))
        local DSR = 1 - math.exp(-1 / (0.05 * rate))
        local DFA = 1 - math.exp(-1 / (0.005 * rate))
        local DFR = 1 - math.exp(-1 / (0.04 * rate))
        if sendOn then
          sxB0[1], sxB1[1], sxB2[1], sxA1[1], sxA2[1] = biquad("hp", 90, 0, 0.7071, rate)
          sxB0[2], sxB1[2], sxB2[2], sxA1[2], sxA2[2] = biquad("lp", math.min(6000, rate * 0.4), 0, 0.7071, rate)
          sdB0, sdB1, sdB2, sdA1, sdA2 = biquad("hp", math.min(5200, rate * 0.4), 0, 0.7071, rate)
          for c = 0, ch - 1 do
            sxz1[c] = { 0, 0 }
            sxz2[c] = { 0, 0 }
            sdz1[c] = 0
            sdz2[c] = 0
            sdEnv[c] = 0
            fEnv[c] = 0
          end
        end

        local outLen = len + count * D + tail
        local R = math.max(count * D, erMaxS) + 1     -- ring buffer of recent (cleaned) input samples
        -- a plain Lua table is much faster to read than a Java array
        local ring = {}
        for q = 1, R do ring[q] = 0 end

        -- soft limiter: keeps loud peaks from crackling after echo/reverb are added
        local panOn = (panMode ~= nil and panMode > 1 and ch == 2)
        local panStep = 0
        if panOn then panStep = 2 * math.pi / (rate * panCycle) end
        local panGL, panGR = 1, 1
        local TH = 26000
        local KNEE = 32767 - TH
        -- smooth limiter: lowers the whole sound a little when it gets too loud, so there is no cutting
        local LTH = 28500
        local lgain = 1
        local LAT = 1 - math.exp(-1 / (0.0004 * rate))
        local LREL = 1 - math.exp(-1 / (0.12 * rate))

        local kD = {}                                 -- delay of every echo repeat, in samples
        for k = 1, count do kD[k] = k * D end

        local BLOCK = 4096
        local floor, exp, sin, cos = math.floor, math.exp, math.sin, math.cos
        local sunpack, spack, tunpack, srep = string.unpack, string.pack, table.unpack, string.rep
        local fmtCache = {}
        local function fmtFor(n)
          local f = fmtCache[n]
          if f == nil then
            f = "<" .. srep("h", n)
            fmtCache[n] = f
          end
          return f
        end

        -- WAV header
        local dataLen = outLen * 2
        local hb = ByteBuffer.allocate(44).order(LE)
        local function putStr(s) for i = 1, #s do hb.put(string.byte(s, i)) end end
        putStr("RIFF"); hb.putInt(36 + dataLen); putStr("WAVE")
        putStr("fmt "); hb.putInt(16); hb.putShort(1); hb.putShort(ch)
        hb.putInt(rate); hb.putInt(rate * ch * 2); hb.putShort(ch * 2); hb.putShort(16)
        putStr("data"); hb.putInt(dataLen)

        local sink = nil
        if encode then
          local sok, serr = pcall(function() sink = makeM4aSink(outFile, kbps, rate, ch) end)
          if sok then
            activeSink = sink
          else
            -- M4A is not possible on this phone: save a WAV instead, before any heavy work
            sink = nil
            fellBack = true
            fallbackReason = tostring(serr)
            finalFile = (string.gsub(outFile, "%.m4a$", ".wav"))
          end
        end

        local spackH = string.pack
        local wavHeader = spackH("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", 36 + dataLen, "WAVE", "fmt ", 16, 1, ch,
                                 rate, rate * ch * 2, ch * 2, 16, "data", dataLen)
        local fin, fo = nil, nil
        if not passthrough then
          fin = assert(io.open(pcmFile, "rb"))
          if sink ~= nil then
            fo = assert(io.open(tmpOut, "wb"))           -- the encoder reads this file while it is being written
          else
            fo = assert(io.open(finalFile, "wb"))        -- WAV: write the final file directly, no second copy
            fo:write(wavHeader)
          end
          pcall(function() fo:setvbuf("full", 65536) end)
        end

        -- M4A: the encoder works at the same time as the calculation, so saving costs almost no extra time
        local raf, sentBytes = nil, 0
        local CHBe = ch * 2
        local CHUNKe = floor(65536 / CHBe) * CHBe
        local cbufe = nil
        local annSave = makeAnnouncer("Saving the file: ")
        local savingPhase = false
        local function feedEncoder()
          if sink == nil or raf == nil then return end
          local rlen = raf.length()
          if rlen > dataLen then rlen = dataLen end
          while rlen - sentBytes >= CHBe do
            local want = math.min(CHUNKe, rlen - sentBytes)
            want = want - want % CHBe
            raf.seek(sentBytes)
            local got = 0
            while got < want do
              local r = raf.read(cbufe, got, want - got)
              if r < 0 then break end
              got = got + r
            end
            got = got - got % CHBe
            if got <= 0 then break end
            sink.write(cbufe, got)
            sentBytes = sentBytes + got
            if savingPhase and dataLen > 0 then annSave(sentBytes * 100 / dataLen) end
            if got < want then break end
          end
        end
        if sink ~= nil then
          cbufe = Array.newInstance(byteType, CHUNKe)
          raf = luajava.new(luajava.bindClass("java.io.RandomAccessFile"), passthrough and pcmFile or tmpOut, "r")
        end
        local blockCount = 0

        local i = 0
        local annApply = makeAnnouncer("Applying " .. what .. ": ")
        local fadeStart = outLen - fadeLen
        local omd = 1 - damp
        local outT = {}
        local wobOn = (RVX.wobSize > 0)
        local wlpA = RVX.wlpA

        while (not passthrough) and i < outLen do
          local n = math.min(BLOCK, outLen - i)

          -- read the input samples of this block: one read and one unpack
          -- (no Java array access per sample, that was the slow part)
          local xs, avail = nil, 0
          if i < len then
            local wantOut = math.min(n, len - i)
            if dup then
              local data = fin:read(floor(wantOut / 2) * 2)
              if data ~= nil then
                local got = floor(#data / 2)
                if got > 0 then
                  local vals = { sunpack(fmtFor(got), data) }
                  local t = {}
                  for q = 1, got do
                    local s = vals[q]
                    t[2 * q - 1] = s
                    t[2 * q] = s
                  end
                  xs = t
                  avail = got * 2
                end
              end
            else
              local data = fin:read(wantOut * 2)
              if data ~= nil then
                local got = floor(#data / 2)
                if got > 0 then
                  xs = { sunpack(fmtFor(got), data) }
                  avail = got
                end
              end
            end
          end

          for b = 0, n - 1 do
            local idx = i + b
            local c = idx % ch
            local f = idx // ch
            local x = 0
            if b < avail then x = xs[b + 1] end

            -- Voice Enhancer: rumble cut, bass/warmth/clarity/air, warmth, de-esser, compressor
            if toneOn and b < avail then
              local y = x
              local z1c, z2c = Z1[c], Z2[c]
              for q = 1, NS do
                local out = B0[q] * y + z1c[q]
                z1c[q] = B1[q] * y - A1[q] * out + z2c[q]
                z2c[q] = B2[q] * y - A2[q] * out
                y = out
              end
              if SAT > 0 then
                local ay = y
                if ay < 0 then ay = -ay end
                y = y / (1 + 2 * SAT * ay / 32768)
              end
              if hasDe then
                local hpo = DB0 * y + hz1[c]
                hz1[c] = DB1 * y - DA1 * hpo + hz2[c]
                hz2[c] = DB2 * y - DA2 * hpo
                local lv = hpo
                if lv < 0 then lv = -lv end
                local se = sEnv[c]
                if lv > se then se = se + SA * (lv - se) else se = se + SR * (lv - se) end
                sEnv[c] = se
                if se > DTHR then
                  y = y - hpo * (1 - (DTHR / se) ^ DEX)
                end
              end
              if hasComp then
                local lv = y
                if lv < 0 then lv = -lv end
                local ce = cEnv[c]
                if lv > ce then ce = ce + CA * (lv - ce) else ce = ce + CR * (lv - ce) end
                cEnv[c] = ce
                if ce > CTHR then
                  y = y * (ce / CTHR) ^ CEX
                end
              end
              y = y * OUTG
              if y > 32767 then y = 32767 elseif y < -32768 then y = -32768 end
              x = y
            end

            local v = x

            -- clean send: rumble removed, harsh top cut, sharp "s" softened (used by echo and reverb)
            local ys = 0
            if sendOn then
              ys = x
              local z1c, z2c = sxz1[c], sxz2[c]
              local o1 = sxB0[1] * ys + z1c[1]
              z1c[1] = sxB1[1] * ys - sxA1[1] * o1 + z2c[1]
              z2c[1] = sxB2[1] * ys - sxA2[1] * o1
              ys = o1
              local o2 = sxB0[2] * ys + z1c[2]
              z1c[2] = sxB1[2] * ys - sxA1[2] * o2 + z2c[2]
              z2c[2] = sxB2[2] * ys - sxA2[2] * o2
              ys = o2
              -- de-esser: when the top band is strong compared with the whole sound, turn it down
              local hpo = sdB0 * ys + sdz1[c]
              sdz1[c] = sdB1 * ys - sdA1 * hpo + sdz2[c]
              sdz2[c] = sdB2 * ys - sdA2 * hpo
              local a = hpo
              if a < 0 then a = -a end
              local se = sdEnv[c]
              if a > se then se = se + DSA * (a - se) else se = se + DSR * (a - se) end
              sdEnv[c] = se
              local ay = ys
              if ay < 0 then ay = -ay end
              local fe = fEnv[c]
              if ay > fe then fe = fe + DFA * (ay - fe) else fe = fe + DFR * (ay - fe) end
              fEnv[c] = fe
              if se > 250 and se > 0.3 * fe then
                ys = ys - hpo * (1 - (0.3 * fe / se) ^ 0.8)
              end
              ring[idx % R + 1] = ys
            end

            -- echo: darker and quieter with every repeat
            if count > 0 then
              local ts, gc = tapSt[c], gk[c]
              for k = 1, count do
                local raw = ring[(idx - kD[k]) % R + 1]
                local s0 = ts[k]
                local s = s0 + tapLA[k] * (raw - s0)
                ts[k] = s
                v = v + s * gc[k]
              end
            end
            local rin = ys + (v - x)      -- cleaned voice plus echoes: the input of the reverb

            -- reverb
            if rv ~= nil then
              local st = rv[c]
              -- send: remove bass, then pre-delay
              local lpv = st.lp + aHP * (rin - st.lp)
              st.lp = lpv
              local pd = st.pd
              local pp = f % pdN + 1
              local send = pd[pp]
              pd[pp] = rin - lpv

              local wet = 0
              local cb, csz, cst, cfb, cig = st.cb, st.csz, st.cst, st.cfb, st.cig
              for m = 1, NC do
                local buf = cb[m]
                local p = f % csz[m] + 1
                local o = buf[p]
                local s = o * omd + cst[m] * damp
                cst[m] = s
                buf[p] = send * cig[m] + s * cfb[m]
                wet = wet + o
              end
              local ab, asz = st.ab, st.asz
              for m = 1, 4 do
                local buf = ab[m]
                local p = f % asz[m] + 1
                local bo = buf[p]
                buf[p] = wet + bo * 0.5
                wet = bo - wet
              end
              if wlpA > 0 then
                st.wl = st.wl + wlpA * (wet - st.wl)
                st.wl2 = st.wl2 + wlpA * (st.wl - st.wl2)
                wet = st.wl2
              end
              if wobOn then
                local wb, wp, wsz = st.wb, st.wp, RVX.wobSize
                wb[wp] = wet
                st.ph = st.ph + RVX.wobInc
                if st.ph > 6.2831853 then st.ph = st.ph - 6.2831853 end
                local rp = wp - (RVX.wobBase + RVX.wobDepth * sin(st.ph))
                while rp < 1 do rp = rp + wsz end
                local i0 = floor(rp)
                local fr = rp - i0
                if i0 > wsz then i0 = wsz end
                local i1 = i0 + 1
                if i1 > wsz then i1 = 1 end
                wet = wb[i0] * (1 - fr) + wb[i1] * fr
                wp = wp + 1
                if wp > wsz then wp = 1 end
                st.wp = wp
              end
              v = v + wet * mix
              if erOn then
                local ed = erD[c]
                local e = ring[(idx - ed[1]) % R + 1] * 0.60 + ring[(idx - ed[2]) % R + 1] * 0.48
                        + ring[(idx - ed[3]) % R + 1] * 0.38 + ring[(idx - ed[4]) % R + 1] * 0.30
                v = v + e * erMix
              end

              -- smooth fade at the very end of the reverb tail
              if fadeLen > 0 and idx >= fadeStart then
                local fd = (outLen - idx) / fadeLen
                if fd < 0 then fd = 0 end
                v = v * fd * fd
              end
            end

            -- sound movement between the left and right ear
            if panOn then
              if c == 0 then
                local ph = f * panStep
                local sn = sin(ph)
                local p = sn * panWidth
                local dist = 1
                if panMode == 3 then
                  dist = 0.88 + 0.12 * cos(ph)
                elseif panMode == 4 then
                  p = sn * 3
                  if p > 1 then p = 1 elseif p < -1 then p = -1 end
                  p = p * panWidth
                end
                local ang = (p + 1) * 0.7853982
                panGL = cos(ang) * 1.4142 * dist
                panGR = sin(ang) * 1.4142 * dist
                v = v * panGL
              else
                v = v * panGR
              end
            end

            -- smooth limiter: the whole sound is lowered a little instead of the peaks being cut
            if v ~= v then v = 0 end
            local av = v
            if av < 0 then av = -av end
            local tg = 1
            if av > LTH then tg = LTH / av end
            if tg < lgain then lgain = lgain + (tg - lgain) * LAT else lgain = lgain + (tg - lgain) * LREL end
            v = v * lgain
            if v > 32700 then v = 32700 elseif v < -32700 then v = -32700 end
            outT[b + 1] = floor(v + 0.5)
          end

          fo:write(spack(fmtFor(n), tunpack(outT, 1, n)))
          i = i + n
          if sink ~= nil then
            blockCount = blockCount + 1
            if blockCount % 8 == 0 then
              fo:flush()
              feedEncoder()
            end
          end

          annApply(i * 100 / outLen)
        end

        if fin ~= nil then fin:close() end
        if fo ~= nil then
          fo:flush()
          fo:close()
        end

        savingPhase = true
        if sink ~= nil then
          -- send what the encoder has not received yet, then let it finish
          annSave(0, true)
          feedEncoder()
          raf.close()
          annSave(100, true)
          sink.finish()
          activeSink = nil
        elseif passthrough then
          -- WAV without any calculation: header plus the audio, copied in big pieces
          annSave(0, true)
          local fw = assert(io.open(finalFile, "wb"))
          local fr = assert(io.open(pcmFile, "rb"))
          fw:write(wavHeader)
          local left = dataLen
          while left > 0 do
            local data = fr:read(math.min(1048576, left))
            if not data or #data == 0 then break end
            fw:write(data)
            left = left - #data
            annSave((dataLen - left) * 100 / dataLen)
          end
          fr:close()
          fw:close()
          annSave(100, true)
        end
      end)

      pcall(function() File(pcmFile).delete() end)
      pcall(function() File(tmpOut).delete() end)

      local cap = string.upper(string.sub(what, 1, 1)) .. string.sub(what, 2)

      if not ok then
        if activeSink ~= nil then pcall(function() activeSink.abort() end) end
        if (not encode) or fellBack then pcall(function() File(finalFile).delete() end) end   -- no half-written WAV left behind
        call("voFinished", "Error: " .. tostring(err))
      elseif maxSeconds > 0 then
        call("voPreviewReady", outFile)
      elseif fellBack then
        call("voResultFile", tostring(finalFile))
        call("voFinished", "Done. " .. cap .. " applied. M4A could not be created (" .. fallbackReason .. "), so it was saved as WAV in Downloads, Audio Video Editor folder: " .. tostring(File(finalFile).getName()))
      elseif encode then
        call("voResultFile", tostring(outFile))
        call("voFinished", "Done. " .. cap .. " applied. Saved as M4A " .. kbps .. " kbps in Downloads, Audio Video Editor folder: " .. tostring(File(outFile).getName()))
      else
        call("voResultFile", tostring(outFile))
        call("voFinished", "Done. " .. cap .. " applied. Saved as WAV in Downloads, Audio Video Editor folder: " .. tostring(File(outFile).getName()))
      end
    end, selectedPath, outPath, count, delayMs, volPct, maxSeconds, TMP_PCM, revPct, roomIdx, UPMIX_MONO, what, kbps, (toneIdx == 11) and 1 or toneIdx, toneVal, revVol, revTypeIdx, revDelayMs, panMode, panCycle, panWidth, (toneIdx == 11) and toneVal or 0, nrMu, nrBeta, vcOn, vcPitch, vcForm, vcMono, vcVibD, vcVibHz)
  end


  previewBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v) startProcess(true) end
  })

  applyBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v) startProcess(false) end
  })


  selectBtn.setOnClickListener(View.OnClickListener {
    onClick = function(v)
      local ok, err = pcall(openSystemFilePicker, false)
      if not ok then voReportError("File picker error", err) end
    end
  })


function voShowMain() showMain() end
function voApply() startProcess(false) end

function voApplyPending()
  if voPendingUri == nil then return end
  if recording then return end
  local uri, name = voPendingUri, voPendingName
  voPendingUri = nil
  local ok, err = pcall(function()
    voStopPreview()
    if selectedPath ~= nil and string.find(selectedPath, "/vo_", 1, true) then
      pcall(function() File(selectedPath).delete() end)
    end
    selectedPath = copyToCache(uri, "vo_" .. sanitizeName(name))
    selectedName = name
    fileText.setText("Selected file: " .. name)
    voRefreshFileButtons()
    voSetStatus("Selected " .. name .. ". Play button is now shown. Tap the file name to unselect")
  end)
  if not ok then voReportError("File error", err) end
end

voRoot = root
pcall(voApplyPending)
return root
end

local function addLabel(parent, t)
    local tv = TextView(ctx)
    tv.setText(t)
    tv.setTextColor(0xFF000000)
    parent.addView(tv)
    return tv
end

local function addSpinner(parent, items, sel)
    local sp = Spinner(ctx)
    local l = ArrayList()
    for _, v in ipairs(items) do l.add(v) end
    sp.setAdapter(ArrayAdapter(ctx, android.R.layout.simple_spinner_dropdown_item, l))
    sp.setSelection(sel)
    parent.addView(sp)
    return sp
end

local function addCheck(parent, text, checked)
    local cb = CheckBox(ctx)
    cb.setText(text)
    cb.setChecked(checked)
    parent.addView(cb)
    return cb
end

local function gainNames()
    local t = {}
    for _, g in ipairs(BG.mainGains) do t[#t + 1] = math.floor(g * 100 + 0.5) .. " percent" end
    return t
end

local function volNames()
    local t = {}
    for v = 10, 100, 10 do t[#t + 1] = v .. " percent" end
    return t
end

local function addSecondaryPicker(text)
    secondaryFileBtn = Button(ctx)
    setT(secondaryFileBtn, text)
    secondaryFileBtn.setBackgroundColor(0xFF9C27B0)
    secondaryFileBtn.setTextColor(0xFFFFFFFF)
    secondaryFileBtn.setOnClickListener(function()
        openSystemFilePicker(true)
    end)
    dynamicLayout.addView(secondaryFileBtn)

    secondaryFileTV = TextView(ctx)
    setT(secondaryFileTV, secondary_file_name and ("Secondary: " .. secondary_file_name) or "No second media selected")
    secondaryFileTV.setTextColor(0xFF666666)
    secondaryFileTV.setBackgroundColor(0xFFEEEEEE)
    secondaryFileTV.setPadding(10, 20, 10, 20)
    dynamicLayout.addView(secondaryFileTV)
end

local function buildBgmControls(parent, tail)
    addLabel(parent, "\nMain audio/video volume (percent of original)")
    spMain = addSpinner(parent, gainNames(), 3)
    addLabel(parent, "Music volume (percent of main audio loudness)")
    spVol = addSpinner(parent, volNames(), 2)
    cbDuck = addCheck(parent, "Audio Ducking (lower music when main audio speaks)", true)
    addLabel(parent, "Ducking strength")
    spDuck = addSpinner(parent, BG.mixDuckNames, 1)
    cbLoop = addCheck(parent, "Loop music if it is shorter than main file", true)
    addLabel(parent, "Preview length")
    local pl = {}
    for _, v in ipairs(BG.previewLens) do pl[#pl + 1] = v .. " seconds" end
    spPrevLen = addSpinner(parent, pl, 0)
    addLabel(parent, "Preview start")
    spPrevStart = addSpinner(parent, BG.previewStartNames, 0)

    previewBtn = Button(ctx)
    setT(previewBtn, "PLAY MIX PREVIEW")
    previewBtn.setBackgroundColor(0xFF4CAF50)
    previewBtn.setTextColor(0xFFFFFFFF)
    previewBtn.setPadding(15, 20, 15, 20)
    previewBtn.setOnClickListener(safe(function()
        startJob(true)
    end))
    tail.addView(previewBtn)

    lblStatus = addLabel(tail, "")
    resultBox = makeResultBox(lblStatus)
    tail.addView(resultBox)
end

local function buildRecControls(parent, tail)
    addLabel(parent, "\nMusic volume (percent of voice loudness)")
    R.spVol = addSpinner(parent, volNames(), 2)
    addLabel(parent, "Voice volume (percent of original)")
    R.spMain = addSpinner(parent, gainNames(), 3)
    R.cbDuck = addCheck(parent, "Audio Ducking (lower music when you speak)", true)
    addLabel(parent, "Ducking strength")
    R.spDuck = addSpinner(parent, BG.duckNames, 1)
    addLabel(parent, "Voice detection sensitivity")
    R.spSens = addSpinner(parent, BG.sensNames, 1)
    R.cbLoop = addCheck(parent, "Loop music if it ends while recording", true)

    R.btnToggle = Button(ctx)
    setT(R.btnToggle, recording and "Stop Recording" or "Start Recording")
    R.btnToggle.setBackgroundColor(0xFFE91E63)
    R.btnToggle.setTextColor(0xFFFFFFFF)
    R.btnToggle.setPadding(15, 20, 15, 20)
    R.btnToggle.setOnClickListener(safe(function()
        if recording then
            stopRecording(false)
        else
            startRecording()
        end
    end))
    tail.addView(R.btnToggle)

    R.lblStatus = addLabel(tail, "Use headphones so the microphone does not record the music.")
    R.recResultBox = makeResultBox(R.lblStatus)
    tail.addView(R.recResultBox)
end

function onDestroy()
    if voCleanup then pcall(voCleanup) end
    pcall(function() uiHandler.removeCallbacksAndMessages(nil) end)
    pcall(stopVideoPreview)
    if recording then pcall(stopRecording, true) end
    pcall(function() keepScreen(false) end)
end

function setupActivityUI()
    activity.setTitle("Audio Video Editor")
    pcall(function() ctx.setRequestedOrientation(1) end)
    pcall(function()
        if SDK >= 33 and ctx.checkSelfPermission("android.permission.POST_NOTIFICATIONS") ~= 0 then
            ctx.requestPermissions(strArray({ "android.permission.POST_NOTIFICATIONS" }), 90)
        end
    end)
    pcall(function()
        if SDK >= 23 and SDK <= 28 and ctx.checkSelfPermission("android.permission.WRITE_EXTERNAL_STORAGE") ~= 0 then
            ctx.requestPermissions(strArray({ "android.permission.WRITE_EXTERNAL_STORAGE" }), 89)
        end
    end)

    local scrollView = ScrollView(ctx)
    scrollView.setLayoutParams(LinearLayout.LayoutParams(-1, -1))
    scrollView.setFillViewport(true)
    scrollView.setBackgroundColor(0xFFFFFFFF)
    mainScrollView = scrollView
    pcall(function() scrollView.setFitsSystemWindows(true) end)

    local scrollContent = LinearLayout(ctx)
    scrollContent.setOrientation(1)
    scrollContent.setPadding(40, 40, 40, 40)
    scrollView.addView(scrollContent)

    local devTV = TextView(ctx)
    setT(devTV, "Developers: Sabir Jamil & Prince Nabeel")
    devTV.setGravity(Gravity.CENTER)
    devTV.setTextSize(14)
    devTV.setTextColor(0xFF666666)
    devTV.setPadding(0, 0, 0, 20)
    scrollContent.addView(devTV)

    local btnSelectPrimary = Button(ctx)
    setT(btnSelectPrimary, "SELECT MEDIA (AUDIO/VIDEO)")
    btnSelectPrimary.setBackgroundColor(0xFFFF9800)
    btnSelectPrimary.setTextColor(0xFFFFFFFF)
    btnSelectPrimary.setPadding(15, 25, 15, 25)
    btnSelectPrimary.setTextSize(16)
    uiSelBtn = btnSelectPrimary
    btnSelectPrimary.setOnClickListener(function()
        openSystemFilePicker(false)
    end)
    scrollContent.addView(btnSelectPrimary)

    primaryFileTV = TextView(ctx)
    setT(primaryFileTV, "No primary media selected")
    primaryFileTV.setGravity(Gravity.CENTER)
    primaryFileTV.setTextSize(14)
    primaryFileTV.setTextColor(0xFF666666)
    primaryFileTV.setPadding(10, 20, 10, 20)
    primaryFileTV.setBackgroundColor(0xFFEEEEEE)
    scrollContent.addView(primaryFileTV)

    local spacer2 = TextView(ctx)
    setT(spacer2, "\nSelect Operation:")
    spacer2.setTextColor(0xFF000000)
    scrollContent.addView(spacer2)

    local spinner = Spinner(ctx)
    local options = ArrayList()
    for _, name in ipairs({"Voice Over (Noise Reducer, Voice Changer, Echo, Reverb, 8D)", "Extract Audio", "Video to Audio", "Audio to Video", "Trim", "Silent Video", "Merge Audio", "Merge Video", "Change Audio", "BGM Mix (Music + Ducking)", "Record Voice with Music", "Compress Audio", "Compress Video", "Split (Audio/Video)", "Speed Changer (Audio/Video)", "Reverse Audio", "FX (Sound Effects)", "Aspect Ratio (Video)", "Silence Removal", "Tempo Changer (Audio/Video)", "Volume Booster and Fade (Audio/Video)", "Text to Speech"}) do
        options.add(name)
    end
    local adapter = ArrayAdapter(ctx, android.R.layout.simple_spinner_item, options)
    adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
    spinner.setAdapter(adapter)
    opSpinner = spinner
    scrollContent.addView(spinner)

    dynamicLayout = LinearLayout(ctx)
    dynamicLayout.setOrientation(1)
    dynamicLayout.setPadding(0, 20, 0, 20)
    scrollContent.addView(dynamicLayout)

    previewContainer = LinearLayout(ctx)
    previewContainer.setOrientation(1)
    previewContainer.setPadding(0, 0, 0, 0)
    scrollContent.addView(previewContainer)

    local function updateDynamicControls(position)
        pcall(function() if TTS.textET then TTS.saved = tostring(TTS.textET.getText()) end end)
        current_operation = position
        startPrefix = "Start Time: "
        pcall(function()
            local v = (position == 16) and 8 or 0
            local vSel = (position == 16 or position == 4 or position == 18 or position == 23) and 8 or 0   -- Merge uses its own single file button
            if uiSelBtn then uiSelBtn.setVisibility(vSel) end
            if primaryFileTV then primaryFileTV.setVisibility(vSel) end
            if uiExecBtn then uiExecBtn.setVisibility(v) end
            if uiTtsTestBtn then uiTtsTestBtn.setVisibility(position == 23 and 0 or 8) end
        end)
        dynamicLayout.removeAllViews()
        previewContainer.removeAllViews()

        if position == 1 or position == 2 then
            local descTV = TextView(ctx)
            setT(descTV, "Select exact Start and End time:")
            descTV.setTextColor(0xFF666666)
            dynamicLayout.addView(descTV)

            local durationTV = TextView(ctx)
            setT(durationTV, "Total Duration: " .. formatDurationMs(primary_file_duration))
            durationTV.setTextColor(0xFF009688)
            durationTV.setTextSize(14)
            durationTV.setTypeface(nil, 1)
            durationTV.setPadding(0, 5, 0, 10)
            dynamicLayout.addView(durationTV)

            startTimeBtn = Button(ctx)
            setT(startTimeBtn, "Start Time: Not Set")
            startTimeBtn.setBackgroundColor(0xFF03A9F4)
            startTimeBtn.setTextColor(0xFFFFFFFF)
            startTimeBtn.setOnClickListener(function()
                showTimePickerDialog(true)
            end)
            dynamicLayout.addView(startTimeBtn)

            endTimeBtn = Button(ctx)
            setT(endTimeBtn, "End Time: Not Set")
            endTimeBtn.setBackgroundColor(0xFF03A9F4)
            endTimeBtn.setTextColor(0xFFFFFFFF)
            endTimeBtn.setOnClickListener(function()
                showTimePickerDialog(false)
            end)
            dynamicLayout.addView(endTimeBtn)

            playFullBtn = Button(ctx)
            setT(playFullBtn, "PLAY / PAUSE (FULL MEDIA)")
            playFullBtn.setBackgroundColor(0xFF4CAF50)
            playFullBtn.setTextColor(0xFFFFFFFF)
            playFullBtn.setPadding(15, 20, 15, 20)
            playFullBtn.setOnClickListener(function()
                playFull()
            end)
            previewContainer.addView(playFullBtn)

            posTV = TextView(ctx)
            setT(posTV, "Current position: 00:00:00.000")
            posTV.setTextColor(0xFF009688)
            posTV.setTextSize(14)
            posTV.setPadding(0, 10, 0, 10)
            previewContainer.addView(posTV)

            local setStartBtn = Button(ctx)
            setT(setStartBtn, "SET START FROM CURRENT")
            setStartBtn.setBackgroundColor(0xFF03A9F4)
            setStartBtn.setTextColor(0xFFFFFFFF)
            setStartBtn.setPadding(15, 20, 15, 20)
            setStartBtn.setOnClickListener(function()
                setFromCurrent(true)
            end)
            previewContainer.addView(setStartBtn)

            local setEndBtn = Button(ctx)
            setT(setEndBtn, "SET END FROM CURRENT")
            setEndBtn.setBackgroundColor(0xFF03A9F4)
            setEndBtn.setTextColor(0xFFFFFFFF)
            setEndBtn.setPadding(15, 20, 15, 20)
            setEndBtn.setOnClickListener(function()
                setFromCurrent(false)
            end)
            previewContainer.addView(setEndBtn)

            local fSpacer = TextView(ctx)
            setT(fSpacer, "\n")
            previewContainer.addView(fSpacer)

            playStartBtn = Button(ctx)
            setT(playStartBtn, "PLAY FROM START")
            playStartBtn.setBackgroundColor(0xFF4CAF50)
            playStartBtn.setTextColor(0xFFFFFFFF)
            playStartBtn.setPadding(15, 20, 15, 20)
            playStartBtn.setOnClickListener(function()
                playSegment(1)
            end)
            previewContainer.addView(playStartBtn)

            local pSpacer = TextView(ctx)
            setT(pSpacer, "\n")
            previewContainer.addView(pSpacer)

            playEndBtn = Button(ctx)
            setT(playEndBtn, "PLAY FROM END")
            playEndBtn.setBackgroundColor(0xFF4CAF50)
            playEndBtn.setTextColor(0xFFFFFFFF)
            playEndBtn.setPadding(15, 20, 15, 20)
            playEndBtn.setOnClickListener(function()
                playSegment(2)
            end)
            previewContainer.addView(playEndBtn)

        elseif position == 4 or position == 18 then
            if position == 4 then
                addLabel(dynamicLayout, "Merge Audio: tap ADD FILE TO MERGE LIST to choose each file, one after the other, in the order you want them joined. Add at least two files. The files can be in different audio formats (MP3, M4A, WAV, OGG, FLAC and more). You can also add a video, its sound is used. The result is an M4A file.")
            else
                addLabel(dynamicLayout, "Merge Video: tap ADD FILE TO MERGE LIST to choose each video, one after the other, in the order you want them joined. Add at least two videos. The videos can be in different formats and sizes. If they differ, they are converted to the size of the first video, which takes more time. The result is an MP4 file.")
            end
            local addBtn = Button(ctx)
            setT(addBtn, "ADD FILE TO MERGE LIST")
            addBtn.setBackgroundColor(0xFF9C27B0)
            addBtn.setTextColor(0xFFFFFFFF)
            addBtn.setPadding(15, 25, 15, 25)
            addBtn.setOnClickListener(function()
                if primary_file_uri == nil then
                    openSystemFilePicker(false)          -- the first file
                else
                    openSystemFilePicker(true, true)     -- every other file
                end
            end)
            dynamicLayout.addView(addBtn)

            mergeTV = TextView(ctx)
            mergeTV.setTextColor(0xFF666666)
            mergeTV.setBackgroundColor(0xFFEEEEEE)
            mergeTV.setPadding(10, 20, 10, 20)
            dynamicLayout.addView(mergeTV)
            refreshMergeText()

            local rmBtn = Button(ctx)
            setT(rmBtn, "REMOVE LAST FILE")
            rmBtn.setBackgroundColor(0xFF9C27B0)
            rmBtn.setTextColor(0xFFFFFFFF)
            rmBtn.setOnClickListener(function()
                if #merge_list > 0 then
                    table.remove(merge_list)
                elseif primary_file_uri then
                    primary_file_uri, primary_file_name, primary_file_duration, primary_file_size = nil, nil, 0, 0
                    if primaryFileTV then setT(primaryFileTV, "No primary media selected") end
                end
                refreshMergeText()
            end)
            dynamicLayout.addView(rmBtn)

            local clrBtn = Button(ctx)
            setT(clrBtn, "CLEAR LIST")
            clrBtn.setBackgroundColor(0xFF9C27B0)
            clrBtn.setTextColor(0xFFFFFFFF)
            clrBtn.setOnClickListener(function()
                for i = #merge_list, 1, -1 do table.remove(merge_list, i) end
                primary_file_uri, primary_file_name, primary_file_duration, primary_file_size = nil, nil, 0, 0
                if primaryFileTV then setT(primaryFileTV, "No primary media selected") end
                refreshMergeText()
            end)
            dynamicLayout.addView(clrBtn)

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY FIRST FILE")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)
        elseif position == 4 or position == 5 then
            secondaryFileBtn = Button(ctx)
            setT(secondaryFileBtn, "SELECT SECOND MEDIA (AUDIO/VIDEO)")
            secondaryFileBtn.setBackgroundColor(0xFF9C27B0)
            secondaryFileBtn.setTextColor(0xFFFFFFFF)
            secondaryFileBtn.setOnClickListener(function()
                openSystemFilePicker(true)
            end)
            dynamicLayout.addView(secondaryFileBtn)

            secondaryFileTV = TextView(ctx)
            setT(secondaryFileTV, secondary_file_name and ("Secondary: " .. secondary_file_name) or "No second media selected")
            secondaryFileTV.setTextColor(0xFF666666)
            secondaryFileTV.setBackgroundColor(0xFFEEEEEE)
            secondaryFileTV.setPadding(10, 20, 10, 20)
            dynamicLayout.addView(secondaryFileTV)

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY PREVIEW")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)
        elseif position == 13 then
            addSecondaryPicker("SELECT EFFECT SOUND")
            startPrefix = "Effect Start: "

            local durationTV = TextView(ctx)
            setT(durationTV, "Total Duration: " .. formatDurationMs(primary_file_duration))
            durationTV.setTextColor(0xFF009688)
            durationTV.setTextSize(14)
            durationTV.setTypeface(nil, 1)
            durationTV.setPadding(0, 10, 0, 10)
            dynamicLayout.addView(durationTV)

            startTimeBtn = Button(ctx)
            setT(startTimeBtn, "Effect Start: Not Set")
            startTimeBtn.setBackgroundColor(0xFF03A9F4)
            startTimeBtn.setTextColor(0xFFFFFFFF)
            startTimeBtn.setOnClickListener(function()
                showTimePickerDialog(true)
            end)
            dynamicLayout.addView(startTimeBtn)

            endTimeBtn = Button(ctx)
            setT(endTimeBtn, "End Time: Not Set")
            endTimeBtn.setBackgroundColor(0xFF03A9F4)
            endTimeBtn.setTextColor(0xFFFFFFFF)
            endTimeBtn.setOnClickListener(function()
                showTimePickerDialog(false)
            end)
            dynamicLayout.addView(endTimeBtn)

            addLabel(dynamicLayout, "If Effect Start is not set, the effect begins at the start of the file. End Time is optional: if you set it, the effect is repeated or cut to fill the time from the start to the end. If not, the effect plays once in full.")

            addLabel(dynamicLayout, "\nEffect type:")
            optSpinner = addSpinner(dynamicLayout, {
                "Overlay - the media keeps playing and the effect plays on top",
                "Pause - the media pauses while the effect plays"
            }, 0)

            addLabel(dynamicLayout, "Effect volume:")
            compressSpinner = addSpinner(dynamicLayout, {
                "10 percent", "20 percent", "30 percent", "40 percent", "50 percent", "60 percent",
                "70 percent", "80 percent", "90 percent", "100 percent", "150 percent", "200 percent"
            }, 9)

            playFullBtn = Button(ctx)
            setT(playFullBtn, "PLAY / PAUSE (FULL MEDIA)")
            playFullBtn.setBackgroundColor(0xFF4CAF50)
            playFullBtn.setTextColor(0xFFFFFFFF)
            playFullBtn.setPadding(15, 20, 15, 20)
            playFullBtn.setOnClickListener(function()
                playFull()
            end)
            previewContainer.addView(playFullBtn)

            posTV = TextView(ctx)
            setT(posTV, "Current position: 00:00:00.000")
            posTV.setTextColor(0xFF009688)
            posTV.setTextSize(14)
            posTV.setPadding(0, 10, 0, 10)
            previewContainer.addView(posTV)

            local fxSetStart = Button(ctx)
            setT(fxSetStart, "SET START FROM CURRENT")
            fxSetStart.setBackgroundColor(0xFF03A9F4)
            fxSetStart.setTextColor(0xFFFFFFFF)
            fxSetStart.setPadding(15, 20, 15, 20)
            fxSetStart.setOnClickListener(function()
                setFromCurrent(true)
            end)
            previewContainer.addView(fxSetStart)

            local fxSetEnd = Button(ctx)
            setT(fxSetEnd, "SET END FROM CURRENT")
            fxSetEnd.setBackgroundColor(0xFF03A9F4)
            fxSetEnd.setTextColor(0xFFFFFFFF)
            fxSetEnd.setPadding(15, 20, 15, 20)
            fxSetEnd.setOnClickListener(function()
                setFromCurrent(false)
            end)
            previewContainer.addView(fxSetEnd)

        elseif position == 10 then
            startPrefix = "Split Time: "
            local descTV = TextView(ctx)
            setT(descTV, "Split a file into parts without losing quality.")
            descTV.setTextColor(0xFF666666)
            dynamicLayout.addView(descTV)

            local durationTV = TextView(ctx)
            setT(durationTV, "Total Duration: " .. formatDurationMs(primary_file_duration))
            durationTV.setTextColor(0xFF009688)
            durationTV.setTextSize(14)
            durationTV.setTypeface(nil, 1)
            durationTV.setPadding(0, 5, 0, 10)
            dynamicLayout.addView(durationTV)

            addLabel(dynamicLayout, "Split mode:")
            splitModeSpinner = addSpinner(dynamicLayout, {
                "Two parts at the Split Time",
                "Equal parts (set the number of parts)"
            }, 0)

            startTimeBtn = Button(ctx)
            setT(startTimeBtn, "Split Time: Not Set")
            startTimeBtn.setBackgroundColor(0xFF03A9F4)
            startTimeBtn.setTextColor(0xFFFFFFFF)
            startTimeBtn.setOnClickListener(function()
                showTimePickerDialog(true)
            end)
            dynamicLayout.addView(startTimeBtn)

            addLabel(dynamicLayout, "Number of parts for Equal parts (2 to 20):")
            splitPartsET = EditText(ctx)
            splitPartsET.setInputType(InputType.TYPE_CLASS_NUMBER)
            splitPartsET.setText("3")
            dynamicLayout.addView(splitPartsET)

            addLabel(dynamicLayout, "For video files the split point moves back to the nearest key frame, so a part can begin a little earlier than the time you set. Audio files split at the exact time. MP3, OGG and FLAC files must first be converted to M4A with Compress Audio.")

            playFullBtn = Button(ctx)
            setT(playFullBtn, "PLAY / PAUSE (FULL MEDIA)")
            playFullBtn.setBackgroundColor(0xFF4CAF50)
            playFullBtn.setTextColor(0xFFFFFFFF)
            playFullBtn.setPadding(15, 20, 15, 20)
            playFullBtn.setOnClickListener(function()
                playFull()
            end)
            previewContainer.addView(playFullBtn)

            posTV = TextView(ctx)
            setT(posTV, "Current position: 00:00:00.000")
            posTV.setTextColor(0xFF009688)
            posTV.setTextSize(14)
            posTV.setPadding(0, 10, 0, 10)
            previewContainer.addView(posTV)

            local setSplitBtn = Button(ctx)
            setT(setSplitBtn, "SET SPLIT TIME FROM CURRENT")
            setSplitBtn.setBackgroundColor(0xFF03A9F4)
            setSplitBtn.setTextColor(0xFFFFFFFF)
            setSplitBtn.setPadding(15, 20, 15, 20)
            setSplitBtn.setOnClickListener(function()
                setFromCurrent(true)
            end)
            previewContainer.addView(setSplitBtn)

        elseif position == 21 then
            addLabel(dynamicLayout, "\nChange the speed (tempo) of a talk, lecture, recitation or song without changing the pitch of the voice. The voice does not become thin or deep.")
            addLabel(dynamicLayout, "Tempo:")
            compressSpinner = addSpinner(dynamicLayout, {
                "0.5x (half speed)", "0.6x", "0.7x", "0.75x (a little slower)", "0.8x", "0.9x",
                "1.1x", "1.15x", "1.25x (a little faster)", "1.5x (faster)", "1.75x", "2x (double speed)"
            }, 8)
            addLabel(dynamicLayout, "Custom tempo (optional). If you type a number here it is used instead of the list. From 0.5 to 2, for example 1.3:")
            speedET = EditText(ctx)
            speedET.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL)
            speedET.setHint("for example 1.3")
            dynamicLayout.addView(speedET)
            addLabel(dynamicLayout, "Audio (for video files):")
            optSpinner = addSpinner(dynamicLayout, {
                "Change the audio tempo too",
                "Remove the audio"
            }, 0)
            addLabel(dynamicLayout, "Works on audio files and video files. Video files are saved as MP4 and audio files as M4A. Long files take some time.")

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)

        elseif position == 22 then
            addLabel(dynamicLayout, "\nMake the sound louder or quieter, even out the loudness, and add a smooth fade in or fade out. Loud parts are protected, so the sound does not crack.")
            addLabel(dynamicLayout, "What to do:")
            volModeSp = addSpinner(dynamicLayout, {
                "Louder or quieter by a chosen amount",
                "Normalize (as loud as possible without cracking)"
            }, 0)
            addLabel(dynamicLayout, "Amount (used for the first choice):")
            volAmtSp = addSpinner(dynamicLayout, {
                "Down 12 dB (much quieter)", "Down 9 dB", "Down 6 dB", "Down 3 dB (a little quieter)",
                "Up 3 dB (a little louder)", "Up 6 dB (louder)", "Up 9 dB", "Up 12 dB (much louder)",
                "Up 15 dB", "Up 18 dB (very loud)"
            }, 5)
            local fadeNames = { "No fade", "0.5 second", "1 second", "2 seconds", "3 seconds", "5 seconds", "8 seconds", "10 seconds" }
            addLabel(dynamicLayout, "Fade in at the start:")
            fadeInSp = addSpinner(dynamicLayout, fadeNames, 0)
            addLabel(dynamicLayout, "Fade out at the end:")
            fadeOutSp = addSpinner(dynamicLayout, fadeNames, 0)
            addLabel(dynamicLayout, "Works on audio files and video files. Video files are saved as MP4 (the picture is kept) and audio files as M4A.")

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)

        elseif position == 23 then
            addLabel(dynamicLayout, "\nType or paste your text, choose the language, then tap START PROCESS. The speech is saved as an M4A audio file in Downloads. You can then open it in Voice Over to add effects.")
            TTS.textET = EditText(ctx)
            TTS.textET.setHint("Type or paste your text here")
            TTS.textET.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE)
            TTS.textET.setMinLines(6)
            TTS.textET.setGravity(Gravity.TOP)
            TTS.textET.setText(TTS.saved)
            dynamicLayout.addView(TTS.textET)

            local pasteBtn = Button(ctx)
            setT(pasteBtn, "PASTE TEXT FROM CLIPBOARD")
            pasteBtn.setBackgroundColor(0xFF9C27B0)
            pasteBtn.setTextColor(0xFFFFFFFF)
            pasteBtn.setOnClickListener(function()
                pcall(function()
                    local cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
                    local clip = cm.getPrimaryClip()
                    if clip ~= nil and clip.getItemCount() > 0 then
                        TTS.textET.setText(clip.getItemAt(0).coerceToText(ctx))
                    else
                        Toast.makeText(ctx, "The clipboard is empty", Toast.LENGTH_SHORT).show()
                    end
                end)
            end)
            dynamicLayout.addView(pasteBtn)

            local clearBtn = Button(ctx)
            setT(clearBtn, "CLEAR TEXT")
            clearBtn.setBackgroundColor(0xFF9C27B0)
            clearBtn.setTextColor(0xFFFFFFFF)
            clearBtn.setOnClickListener(function()
                pcall(function() TTS.textET.setText("") end)
            end)
            dynamicLayout.addView(clearBtn)

            addLabel(dynamicLayout, "Google Text-to-Speech language (installed voices only):")
            TTS.langSp = addSpinner(dynamicLayout, { "Loading Google TTS languages..." }, 0)
            addLabel(dynamicLayout, "Only Google Text-to-Speech is used. The default installed voice for the selected language will be selected automatically.")
            addLabel(dynamicLayout, "Speaking speed:")
            TTS.rateSp = addSpinner(dynamicLayout, { "0.5x (very slow)", "0.75x (slow)", "1x (normal)", "1.25x (fast)", "1.5x (faster)", "2x (fastest)" }, 2)
            addLabel(dynamicLayout, "Voice pitch:")
            TTS.pitchSp = addSpinner(dynamicLayout, { "Very low", "Low", "Normal", "High", "Very high" }, 2)
            addLabel(dynamicLayout, "Long text is read in parts and joined into one file. If a language is missing, install its voice in the phone settings, under Text-to-speech.")
            TTS.ensure(function(ready)
                if ready then
                    TTS.fill()
                else
                    pcall(function()
                        TTS.langSp.setAdapter(ArrayAdapter(ctx, android.R.layout.simple_spinner_dropdown_item, {"Google Text-to-Speech is not installed"}))
                    end)
                end
            end)

        elseif position == 11 or position == 12 then
            if position == 11 then
                addLabel(dynamicLayout, "\nSpeed:")
                compressSpinner = addSpinner(dynamicLayout, {
                    "0.25x (very slow)",
                    "0.5x (half speed)",
                    "0.75x (a little slower)",
                    "1.25x (a little faster)",
                    "1.5x (faster)",
                    "2x (double speed)",
                    "3x (very fast)",
                    "4x (fastest)"
                }, 1)
                addLabel(dynamicLayout, "Custom speed (optional). If you type a number here it is used instead of the list above. From 0.25 to 4, for example 1.75:")
                speedET = EditText(ctx)
                speedET.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL)
                speedET.setHint("for example 1.75")
                dynamicLayout.addView(speedET)
                addLabel(dynamicLayout, "Audio (for video files):")
                optSpinner = addSpinner(dynamicLayout, {
                    "Change the audio speed too (the voice pitch changes)",
                    "Remove the audio"
                }, 0)
                addLabel(dynamicLayout, "Works on audio and video files, and makes them slower or faster. Video files are saved as MP4 and audio files as M4A.")
            else
                addLabel(dynamicLayout, "\nPlays the sound backwards. Works on audio files, and on video files too (the result is an M4A audio file with the reversed sound). Long files take some time.")
            end

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)

        elseif position == 14 then
            addLabel(dynamicLayout, "\nChoose the shape of the video for the place where you will upload it:")
            compressSpinner = addSpinner(dynamicLayout, {
                "9:16 Vertical - TikTok, Reels, YouTube Shorts, WhatsApp Status",
                "16:9 Landscape - YouTube",
                "1:1 Square - Facebook and Instagram posts",
                "4:5 Portrait - Facebook and Instagram feed",
                "4:3 - older style landscape",
                "3:4 - older style portrait"
            }, 0)
            addLabel(dynamicLayout, "How to fit the picture:")
            optSpinner = addSpinner(dynamicLayout, {
                "Fit - the whole picture is kept and black bars are added",
                "Fill - the picture fills the frame and the edges are cut"
            }, 0)
            addLabel(dynamicLayout, "The video is converted again, so it can take a while for long videos, and the screen stays on. The result is an MP4 file. Sound is kept.")

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)

        elseif position == 19 then
            addLabel(dynamicLayout, "Audio to Video: first select your audio file with the button at the top. Then add your pictures. The video is exactly as long as the audio, and the pictures play one after the other with smooth transitions and slow movement.")
            local addPicBtn = Button(ctx)
            setT(addPicBtn, "ADD PICTURES")
            addPicBtn.setBackgroundColor(0xFF9C27B0)
            addPicBtn.setTextColor(0xFFFFFFFF)
            addPicBtn.setPadding(15, 25, 15, 25)
            addPicBtn.setOnClickListener(function()
                openPicturePicker()
            end)
            dynamicLayout.addView(addPicBtn)

            local rmPicBtn = Button(ctx)
            setT(rmPicBtn, "REMOVE LAST PICTURE")
            rmPicBtn.setBackgroundColor(0xFF607D8B)
            rmPicBtn.setTextColor(0xFFFFFFFF)
            rmPicBtn.setOnClickListener(function()
                table.remove(picture_list)
                refreshPictureText()
            end)
            dynamicLayout.addView(rmPicBtn)

            local clrPicBtn = Button(ctx)
            setT(clrPicBtn, "CLEAR PICTURES")
            clrPicBtn.setBackgroundColor(0xFF607D8B)
            clrPicBtn.setTextColor(0xFFFFFFFF)
            clrPicBtn.setOnClickListener(function()
                for i = #picture_list, 1, -1 do table.remove(picture_list, i) end
                refreshPictureText()
            end)
            dynamicLayout.addView(clrPicBtn)

            picTV = TextView(ctx)
            picTV.setTextColor(0xFF666666)
            picTV.setBackgroundColor(0xFFEEEEEE)
            picTV.setPadding(10, 20, 10, 20)
            dynamicLayout.addView(picTV)
            refreshPictureText()

            addLabel(dynamicLayout, "Transition between pictures:")
            a2vTransSp = addSpinner(dynamicLayout, { "Mixed (all styles, recommended)", "Fade", "Slide", "Zoom", "Slide up", "None (straight cut)" }, 0)
            addLabel(dynamicLayout, "Movement of each picture:")
            a2vMotionSp = addSpinner(dynamicLayout, { "Slow zoom and drift (recommended)", "Slow zoom only", "None (still picture)" }, 0)
            addLabel(dynamicLayout, "Time for each picture:")
            a2vTimeSp = addSpinner(dynamicLayout, { "Fit all pictures to the audio length", "3 seconds each", "5 seconds each", "8 seconds each", "10 seconds each" }, 0)
            addLabel(dynamicLayout, "Video shape:")
            a2vShapeSp = addSpinner(dynamicLayout, { "Landscape 1280x720 (YouTube)", "Landscape 1920x1080 (Full HD)", "Portrait 720x1280 (status, reels)", "Square 720x720" }, 0)
            addLabel(dynamicLayout, "Picture background:")
            a2vFitSp = addSpinner(dynamicLayout, { "Blurred picture background (recommended)", "Black bars", "Fill the screen (crop the picture)" }, 0)
            addLabel(dynamicLayout, "File size and quality:")
            a2vQualitySp = addSpinner(dynamicLayout, { "Balanced size and quality (recommended)", "Small file (best for WhatsApp)", "High quality (bigger file)" }, 0)
            addLabel(dynamicLayout, "With a fixed time, the pictures repeat if the audio is longer. The video fades in and out. Output: MP4 (H.264 + AAC), ready for WhatsApp, Facebook and YouTube. Making the video takes about as long as the audio.")
        elseif position == 20 then
            addLabel(dynamicLayout, "Video to Audio: select a video with the button at the top, choose the format below and tap START PROCESS. The sound of the whole video is saved as an audio file. To cut only a part, or to copy the sound without any change, use Extract Audio.")
            addLabel(dynamicLayout, "Audio format:")
            v2aFmtSp = addSpinner(dynamicLayout, { "M4A (AAC) 128 kbps", "M4A (AAC) 192 kbps", "M4A (AAC) 256 kbps (best quality)", "WAV (uncompressed, big file)" }, 1)
        elseif position == 17 then
            addLabel(dynamicLayout, "\nChange the musical scale (key) of a song or voice without changing its speed. Choose how many semitones to move. Example: C to D is up 2 semitones.")
            local notes = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
            local names = {}
            for v = -12, -1 do
                local n = -v
                local target = notes[((12 - n) % 12) + 1]
                names[#names + 1] = string.format("Down %d semitone%s (%d, for example C to %s)", n, n == 1 and "" or "s", v, target)
            end
            for v = 1, 12 do
                local target = notes[(v % 12) + 1]
                names[#names + 1] = string.format("Up %d semitone%s (+%d, for example C to %s)", v, v == 1 and "" or "s", v, target)
            end
            compressSpinner = addSpinner(dynamicLayout, names, 13)
            addLabel(dynamicLayout, "Custom shift (optional). If you type a number here it is used instead of the list. From -12 to 12, for example 2 or -3 or 1.5:")
            scaleET = EditText(ctx)
            scaleET.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL | InputType.TYPE_NUMBER_FLAG_SIGNED)
            scaleET.setHint("for example 2")
            dynamicLayout.addView(scaleET)
            addLabel(dynamicLayout, "Works on audio files and on video files (the sound of the video is changed and the picture is kept). Long files take some time. The result is an M4A file for audio and an MP4 file for video.")

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)
        elseif position == 16 then
            local r = voGetRoot()
            pcall(function()
                local p = r.getParent()
                if p ~= nil then p.removeView(r) end
            end)
            dynamicLayout.addView(r)
            pcall(voApplyPending)
        elseif position == 15 then
            addLabel(dynamicLayout, "\nRemoves silent parts from an audio file (or the sound of a video file). You decide what counts as silence and how much silence to keep.")
            addSecondaryPicker("OPTIONAL: SELECT A SECOND AUDIO TO JOIN")
            joinCB = addCheck(dynamicLayout, "Join the second audio after the first one, then remove the silence from the joined audio", false)

            addLabel(dynamicLayout, "How quiet is silence (sensitivity):")
            compressSpinner = addSpinner(dynamicLayout, {
                "Quiet room - removes only very quiet parts",
                "Normal",
                "Noisy background - removes more",
                "Very noisy - removes the most"
            }, 1)
            addLabel(dynamicLayout, "Remove a silence only if it is longer than:")
            optSpinner = addSpinner(dynamicLayout, {
                "0.1 second", "0.2 second", "0.3 second", "0.5 second", "1 second", "2 seconds"
            }, 2)
            addLabel(dynamicLayout, "Silence to leave in place of each removed silence:")
            optSpinner2 = addSpinner(dynamicLayout, {
                "None - no silence at all",
                "0.05 second", "0.1 second", "0.2 second", "0.3 second", "0.5 second"
            }, 2)
            addLabel(dynamicLayout, "The result is an M4A file. After saving, the removed time is shown.")

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)

        elseif position == 8 or position == 9 then
            addLabel(dynamicLayout, "\nQuality (lower quality = smaller file size):")
            if position == 8 then
                compressSpinner = addSpinner(dynamicLayout, {
                    "High - 128 kbps (good quality)",
                    "Medium - 96 kbps (recommended)",
                    "Low - 64 kbps",
                    "Very low - 48 kbps (smallest)"
                }, 1)
                addLabel(dynamicLayout, "Output: M4A (AAC). Works with audio files, and with video files too (their audio is compressed).")
            else
                compressSpinner = addSpinner(dynamicLayout, {
                    "High (larger size)",
                    "Medium (recommended)",
                    "Low",
                    "Very low (smallest size)"
                }, 1)
                addLabel(dynamicLayout, "Output: MP4 (H.264 + AAC). The resolution stays the same and the size is reduced by lowering the bitrate. This can take a while for long videos, and the screen stays on while it works.")
            end

            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY ORIGINAL")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)
        elseif position == 6 or position == 7 then
            addSecondaryPicker(position == 6 and "SELECT BACKGROUND MUSIC" or "SELECT RECORDING MUSIC")
            if position == 6 then
                buildBgmControls(dynamicLayout, previewContainer)
            else
                buildRecControls(dynamicLayout, previewContainer)
            end
        else
            previewBtn = Button(ctx)
            setT(previewBtn, "PLAY PREVIEW")
            previewBtn.setBackgroundColor(0xFF4CAF50)
            previewBtn.setTextColor(0xFFFFFFFF)
            previewBtn.setPadding(15, 20, 15, 20)
            previewBtn.setOnClickListener(function()
                playVideoPreview()
            end)
            previewContainer.addView(previewBtn)
        end
    end

    spinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{
        onItemSelected = function(parent, view, position, id)
            local op = opMap[position + 1] or 0
            if not navigatingBack and op ~= current_operation then
                table.insert(opHistory, current_operation)
            end
            navigatingBack = false
            updateDynamicControls(op)
        end
    })

    local function addSpacer()
        local sp = TextView(ctx)
        setT(sp, "\n")
        scrollContent.addView(sp)
    end

    addSpacer()

    local executeBtn = Button(ctx)
    setT(executeBtn, "START PROCESS")
    executeBtn.setBackgroundColor(0xFF2E7D32)
    executeBtn.setTextColor(0xFFFFFFFF)
    executeBtn.setPadding(15, 25, 15, 25)
    executeBtn.setTextSize(16)
    executeBtn.setOnClickListener(function()
        executeOperation()
    end)
    local processRow = LinearLayout(ctx)
    processRow.setOrientation(0)
    local testVoiceBtn = Button(ctx)
    setT(testVoiceBtn, "TEST VOICE")
    testVoiceBtn.setBackgroundColor(0xFF1565C0)
    testVoiceBtn.setTextColor(0xFFFFFFFF)
    testVoiceBtn.setPadding(12, 25, 12, 25)
    testVoiceBtn.setTextSize(14)
    testVoiceBtn.setVisibility(current_operation == 23 and 0 or 8)
    testVoiceBtn.setOnClickListener(function() TTS.test() end)
    uiTtsTestBtn = testVoiceBtn
    local testParams = LinearLayout.LayoutParams(0, -2, 1)
    testParams.rightMargin = 8
    processRow.addView(testVoiceBtn, testParams)
    local processParams = LinearLayout.LayoutParams(0, -2, 1)
    processRow.addView(executeBtn, processParams)
    scrollContent.addView(processRow)
    uiExecBtn = executeBtn

    addSpacer()

    local howToUseBtn = Button(ctx)
    setT(howToUseBtn, "HOW TO USE")
    howToUseBtn.setBackgroundColor(0xFF607D8B)
    howToUseBtn.setTextColor(0xFFFFFFFF)
    howToUseBtn.setPadding(15, 25, 15, 25)
    howToUseBtn.setTextSize(16)
    howToUseBtn.setOnClickListener(function()
        local parts = {
            "AUDIO VIDEO EDITOR - HOW TO USE",
            "",
            "GETTING STARTED",
            "1. Tap SELECT MEDIA and choose an audio or video file.",
            "2. Choose an operation from the dropdown list. Voice Over is the first option and is selected when the app opens.",
            "3. Set the options of that operation, then tap START PROCESS.",
            "4. When it finishes, a message tells you where the file was saved. All results are saved in the Downloads folder, inside the folder named Audio Video Editor.",
            "5. The Back button goes one step back to the previous operation. From the first screen it closes the app.",
            "",
            "SETTING A TIME",
            "Wherever a time is needed, tap the time button and type Hours, Minutes, Seconds and Milliseconds. You can also play the media with PLAY / PAUSE (FULL MEDIA), pause at the point you want, and tap SET START FROM CURRENT or SET END FROM CURRENT. The current position is shown while it plays.",
            "",
            "VOICE OVER (FIRST OPTION, SHOWN WHEN THE APP OPENS)",
            "Adds a professional voice-over finish to any recording: Noise Reducer, Voice Changer, Voice Enhancer, Sound Movement, Echo and Reverb. It is made for naat, tilawat, songs, speeches and any other voice. Everything is done on your phone.",
            "1. Tap Select Audio File (or SELECT MEDIA at the top) and pick your recording, or record with the microphone as described below.",
            "2. Choose the Noise Reducer, Voice Changer, Voice Enhancer, Sound Movement, Echo and Reverb you want. Options you do not use stay hidden.",
            "3. Choose the Save Format, tap Play Preview to hear the first 30 seconds, then tap Apply (or START PROCESS) to create the full file.",
            "NOISE REDUCER: removes steady background noise such as hiss, fan or air conditioner hum. Choose Low, Medium, High or Very High. The noise is measured automatically from the quietest parts of your file, so the recording should have a few short pauses or some seconds of only background noise. Higher levels remove more noise but can make the voice sound slightly thin, so start with Medium.",
            "VOICE CHANGER: changes the voice. Man to Woman, Woman to Man, Child, Deep Voice, Old Man, Giant, Chipmunk, Robot and Alien. It changes the pitch and the voice size separately, so the voice stays natural. The Amount dropdown makes the change Light, Normal or Strong. It works best on one clear voice and long files take some time.",
            "VOICE ENHANCER: Bass Boost, Deep Voice, Warm Voice, Clear Voice, Treble Boost, Naat and Tilawat Polish, Song Vocal, Radio Voice and Loudspeaker. Choose the amount in the next dropdown. The enhancer is applied first, so echo and reverb are built on the improved voice.",
            "SCALE CHANGE: in the same Voice Enhancer dropdown choose Scale Change (change the key), then choose Scale Shift in the next dropdown: up or down 1 to 12 semitones (for example C to D is up 2). The key changes but the speed stays the same. It works best on a single voice or instrument and long files take some time.",
            "SOUND MOVEMENT: makes the voice travel between the left and right ear (use headphones). Smooth, 8D (circling) or Jump. Movement Speed is the seconds for one full round and Movement Width is how far to the sides it goes.",
            "ECHO: Echo Count (1 to 15 repeats), Delay (50 ms to 2 seconds) and Volume of the repeats.",
            "REVERB: Reverb Level, Room Size (Small Room to Masjid Hall), Reverb Type (Normal, Underwater, Cave, Bright Small Room, Metal Tank, Vocal Plate, Studio Vocal, Warm Hall, Cathedral, Dreamy), Reverb Delay and Reverb Volume.",
            "RECORDING: tap Start Recording; the same button becomes Stop Recording. The recording is selected automatically so you can apply effects right away. Recording Mode: Standard, Clean (no processing) or Speech (reduces background noise). Play and Delete Recording buttons appear after recording. Tap the selected file name to unselect it. The first time, allow the microphone permission and tap Start Recording again.",
            "SAVE FORMAT: WAV (lossless, large) or M4A at 192, 128 (recommended) or 64 kbps. Results are saved in Downloads, in the Audio Video Editor folder.",
            "RESULT SCREEN: when the effect is ready you get Main Screen, Share, Play (it becomes Pause) and Delete. The Back button also returns to the main screen.",
            "",
            "EXTRACT AUDIO",
            "Saves the sound of a video (or an audio file) as an M4A file, without losing quality.",
            "",
            "TRIM",
            "Set a Start Time and an End Time, then tap START PROCESS. Choose TRIM to keep only the selected part, or DELETE PART to remove the selected part and join the part before it with the part after it. For video files the cut can move to the nearest key frame.",
            "",
            "SILENT VIDEO",
            "Removes the sound from a video and saves the video only.",
            "",
            "MERGE AUDIO",
            "Tap ADD FILE TO MERGE LIST to choose each file, one after the other, in the order you want them joined. Add at least two files (REMOVE LAST FILE and CLEAR LIST fix mistakes). The files can be in different audio formats, sample rates or mono and stereo. They are all converted and joined into one M4A file. If you add a video, only its sound is used.",
            "",
            "MERGE VIDEO",
            "Works like Merge Audio, but for videos. Add at least two videos in the order you want. If all videos have the same format and size, they are joined at once without any quality loss. If they differ (for example different size, phone camera, WhatsApp or screen recording, or different codecs), every video is converted to the size of the first video and joined into one MP4 file with its sound. This conversion takes more time, about as long as playing the videos. Files that are not videos are refused, use Merge Audio for them.",
            "",
            "VIDEO TO AUDIO",
            "Select a video and choose the format: M4A (AAC) at 128, 192 or 256 kbps, or WAV without any compression. The sound of the whole video is saved as an audio file. To cut a part or copy the sound without any change use Extract Audio.",
            "",
            "AUDIO TO VIDEO",
            "Select your audio file with the button at the top, then tap ADD PICTURES and choose one or many pictures (REMOVE LAST PICTURE and CLEAR PICTURES fix mistakes). The video is exactly as long as the audio. Choose the transition (Mixed, Fade, Slide, Zoom, Slide up or None), the movement of each picture, the time for each picture, the video shape and the background. Pictures of a different shape get a soft blurred background or black bars, or fill the screen. The video fades in and out. File size: Balanced is a good size for sharing, Small file is best for WhatsApp. On some phones the small sizes are made with the software encoder, which can take a little longer.",
            "",
            "CHANGE AUDIO",
            "Select a video, then SELECT SECOND MEDIA. The sound of the video is replaced with the sound of the second file.",
            "",
            "BGM MIX (MUSIC + DUCKING)",
            "Select the main audio or video and the background music. Choose the main volume, the music volume, Audio Ducking (the music gets quieter while the main sound speaks) and its strength, and Loop (repeats the music if it is shorter). Tap PLAY MIX PREVIEW to listen to a short sample from the start point and length you choose, then START PROCESS to save the full mix. After saving you can Play, Share or Delete the result.",
            "",
            "RECORD VOICE WITH MUSIC",
            "Select the music, set the music and voice volumes, ducking and voice detection, then tap Start Recording and speak. The music plays while you record and gets quieter when you speak. Use headphones so the microphone does not record the music. Tap Stop Recording to mix and save. Microphone permission is required.",
            "",
            "COMPRESS AUDIO",
            "Makes an audio file smaller. Choose High, Medium, Low or Very low quality. The result is an M4A file. It works with most audio formats such as MP3, AAC, WAV, OGG and FLAC, and with video files (their sound is compressed). It also converts them to M4A.",
            "",
            "COMPRESS VIDEO",
            "Makes a video file smaller by lowering its bitrate. Choose High, Medium, Low or Very low quality. The resolution stays the same and the result is an MP4 file. Long videos take time and the screen stays on while it works. When it finishes, the old and new sizes are shown.",
            "",
            "SPLIT (AUDIO/VIDEO)",
            "Splits a file into parts without losing quality. Choose Two parts at the Split Time, or Equal parts (2 to 20). Each part is saved as its own file. For video the split point moves back to the nearest key frame. MP3, OGG and FLAC files must first be converted to M4A using Compress Audio.",
            "",
            "SPEED CHANGER (AUDIO/VIDEO)",
            "Makes an audio or video file slower or faster. Choose a speed from 0.25x to 4x, or type your own speed (for example 1.75). For video you can change the audio speed too (the voice pitch changes) or remove the audio. Video is saved as MP4 and audio as M4A.",
            "",
            "REVERSE AUDIO",
            "Plays the sound backwards. It works with audio files, and with video files (the result is an audio file with the reversed sound). Long files take some time.",
            "",
            "FX (SOUND EFFECTS)",
            "Select the main audio or video and SELECT EFFECT SOUND. Set the Effect Start. End Time is optional: if you set it, the effect is repeated or cut to fill the time from the start to the end; otherwise it plays once in full. Choose the effect type: Overlay (the media keeps playing and the effect plays on top) or Pause (the media pauses while the effect plays). Choose the effect volume from 10 to 200 percent, then tap START PROCESS.",
            "",
            "ASPECT RATIO (VIDEO)",
            "Changes the shape of a video for uploading: 9:16 for TikTok, Reels, YouTube Shorts and WhatsApp Status, 16:9 for YouTube, 1:1 or 4:5 for Facebook and Instagram, and 4:3 or 3:4. Choose Fit to keep the whole picture with black bars, or Fill to fill the frame by cutting the edges. The video is converted again, so long videos take time. The result is an MP4 file with the sound kept.",
            "",
            "SILENCE REMOVAL",
            "Removes silent parts from an audio file, or from the sound of a video file. Choose how quiet counts as silence (sensitivity), how long a silence must be before it is removed, and how much silence to leave in its place (None means no silence at all). You can also join a second audio after the first one and remove the silence from the joined audio, including the gap between them. The result is an M4A file and the removed time is shown.",
            "",
            "TEMPO CHANGER (AUDIO/VIDEO)",
            "Makes a talk, lecture, recitation or song faster or slower without changing the pitch of the voice (the voice does not become thin or deep, unlike Speed Changer). Choose a tempo from 0.5x to 2x, or type your own (for example 1.3). For video the picture speed follows the audio. You can also remove the audio of a video. Video is saved as MP4 and audio as M4A.",
            "",
            "VOLUME BOOSTER AND FADE (AUDIO/VIDEO)",
            "Makes sound louder or quieter by 3 to 18 dB, or Normalize makes it as loud as possible without cracking. You can also add a smooth Fade In at the start and Fade Out at the end (0.5 to 10 seconds). Loud parts are protected so the sound does not crack. Works on audio files and video files.",
            "",
            "TEXT TO SPEECH",
            "Type or paste your text (PASTE TEXT FROM CLIPBOARD helps), choose the language, speaking speed and voice pitch, then tap START PROCESS. The speech is saved as an M4A file in Downloads. Long text is read in parts and joined into one file. A voice for the language must be installed on your phone (Settings, Text-to-speech). Then you can open the saved file in Voice Over to add effects.",
            "",
            "BACKGROUND WORK AND NOTIFICATIONS",
            "Processing runs in the background, so the phone stays smooth and you can switch to another app while it works. A notification shows the progress. Allow the notification permission when Android asks. To keep the work running when the screen is off, tap ALLOW BACKGROUND WORK. A window for this app opens; tap Allow. If your phone opens the app information page instead, tap Battery and choose Unrestricted or Don't optimize. When the work finishes while you are in another app, the result is shown when you return.",
            "",
            "PROGRESS AND CANCEL",
            "Long operations show their progress in a window. Merge, Compress, Speed Changer, Tempo Changer, Volume Booster, Text to Speech, Reverse Audio, FX, Aspect Ratio and Silence Removal can be stopped with the Cancel button in that window.",
            "",
            "ERRORS",
            "If something goes wrong, an error window opens. You can select and copy its text, or tap Copy Error, and send it to support.",
            "",
            "SUPPORT & FEEDBACK",
            "Tap SUPPORT & FEEDBACK to open WhatsApp and message the developers with questions, problems or suggestions.",
            "",
            "Developers: Sabir Jamil & Prince Nabeel"
        }
        local sv = ScrollView(ctx)
        local tv = TextView(ctx)
        tv.setText(table.concat(parts, "\n"))
        tv.setTextSize(15)
        tv.setTextColor(0xFF000000)
        tv.setPadding(40, 30, 40, 30)
        sv.addView(tv)
        local dlg = AlertDialog.Builder(ctx)
        dlg.setTitle("How To Use")
        dlg.setView(sv)
        dlg.setPositiveButton("OK", nil)
        dlg.show()
    end)
    scrollContent.addView(howToUseBtn)

    addSpacer()

    local bgBtn = Button(ctx)
    setT(bgBtn, "ALLOW BACKGROUND WORK")
    bgBtn.setBackgroundColor(0xFF795548)
    bgBtn.setTextColor(0xFFFFFFFF)
    bgBtn.setPadding(15, 25, 15, 25)
    bgBtn.setTextSize(16)
    bgBtn.setOnClickListener(function()
        local pkg = tostring(ctx.getPackageName())
        local already = false
        pcall(function()
            local pm = ctx.getSystemService(Context.POWER_SERVICE)
            already = pm.isIgnoringBatteryOptimizations(pkg)
        end)
        if already then
            Toast.makeText(ctx, "Background work is already allowed for this app", Toast.LENGTH_LONG).show()
            return
        end
        local granted = false
        pcall(function()
            granted = (ctx.checkSelfPermission("android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS") == 0)
        end)
        local ok = false
        if granted then
            ok = pcall(function()
                ctx.startActivity(Intent("android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", Uri.parse("package:" .. pkg)))
            end)
        end
        if not ok then
            pcall(function()
                ctx.startActivity(Intent("android.settings.APPLICATION_DETAILS_SETTINGS", Uri.parse("package:" .. pkg)))
            end)
            Toast.makeText(ctx, "Tap Battery, then choose Unrestricted or Don't optimize", Toast.LENGTH_LONG).show()
        end
    end)
    scrollContent.addView(bgBtn)

    addSpacer()

    local supportBtn = Button(ctx)
    setT(supportBtn, "SUPPORT & FEEDBACK")
    supportBtn.setBackgroundColor(0xFF009688)
    supportBtn.setTextColor(0xFFFFFFFF)
    supportBtn.setPadding(15, 25, 15, 25)
    supportBtn.setTextSize(16)
    supportBtn.setOnClickListener(function()
        local ok, err = pcall(function()
            local text = "Hello, I am writing about the Audio Video Editor app."
            local uri = Uri.parse("https://wa.me/923234375740?text=" .. text:gsub(" ", "%%20"))
            local intent = Intent(Intent.ACTION_VIEW, uri)
            ctx.startActivity(intent)
        end)
        if not ok then
            showError("WhatsApp could not be opened", tostring(err))
        end
    end)
    scrollContent.addView(supportBtn)

    addSpacer()

    local exitBtn = Button(ctx)
    setT(exitBtn, "EXIT")
    exitBtn.setBackgroundColor(0xFFF44336)
    exitBtn.setTextColor(0xFFFFFFFF)
    exitBtn.setPadding(15, 25, 15, 25)
    exitBtn.setTextSize(16)
    exitBtn.setOnClickListener(function()
        stopVideoPreview()
        activity.finish()
    end)
    scrollContent.addView(exitBtn)

    activity.setContentView(scrollView)

    pcall(function()
        if SDK >= 33 then
            local cb = luajava.createProxy("android.window.OnBackInvokedCallback", {
                onBackInvoked = function()
                    local ok = pcall(goBack)
                    if not ok then activity.finish() end
                end
            })
            ctx.getOnBackInvokedDispatcher().registerOnBackInvokedCallback(0, cb)
        end
    end)

    updateDynamicControls(16)
    checkPendingCompletionDialog()
end

local ok, err = xpcall(setupActivityUI, function(e)
    return debug.traceback(tostring(e))
end)
if not ok then
    showError("Startup Error", err)
end
