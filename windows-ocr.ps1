param(
  [Parameter(Mandatory = $true, ParameterSetName = "Path")]
  [string] $ImagePath,

  [Parameter(Mandatory = $true, ParameterSetName = "Clipboard")]
  [switch] $Clipboard,

  [string] $Language = "auto"
)

$ErrorActionPreference = "Stop"

function Await-WinRt($AsyncOperation, $ResultType) {
  $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() |
    Where-Object {
      $_.Name -eq "AsTask" -and
      $_.GetParameters().Count -eq 1 -and
      $_.GetParameters()[0].ParameterType.Name -eq "IAsyncOperation``1"
    } |
    Select-Object -First 1).MakeGenericMethod($ResultType)

  $task = $asTask.Invoke($null, @($AsyncOperation))
  $task.Wait()
  return $task.Result
}

Add-Type -AssemblyName System.Runtime.WindowsRuntime

[Windows.Globalization.Language, Windows.Foundation, ContentType = WindowsRuntime] | Out-Null
[Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime] | Out-Null
[Windows.Graphics.Imaging.BitmapDecoder, Windows.Foundation, ContentType = WindowsRuntime] | Out-Null
[Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null

$source = "file"
$tempPath = $null

if ($PSCmdlet.ParameterSetName -eq "Clipboard") {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing

  $image = [System.Windows.Forms.Clipboard]::GetImage()
  if ($null -eq $image) {
    throw "No image found in the clipboard."
  }

  $tempPath = Join-Path ([System.IO.Path]::GetTempPath()) ("local-ocr-clipboard-{0}.png" -f ([guid]::NewGuid()))
  $image.Save($tempPath, [System.Drawing.Imaging.ImageFormat]::Png)
  $image.Dispose()
  $resolved = $tempPath
  $source = "clipboard"
} else {
  $resolved = (Resolve-Path -LiteralPath $ImagePath).Path
}

if ($Language -eq "auto") {
  $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
} else {
  $lang = [Windows.Globalization.Language]::new($Language)
  $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($lang)
}

if ($null -eq $engine) {
  throw "No OCR engine is available for language '$Language'."
}

$file = Await-WinRt ([Windows.Storage.StorageFile]::GetFileFromPathAsync($resolved)) ([Windows.Storage.StorageFile])
$stream = Await-WinRt ($file.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
$decoder = Await-WinRt ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
$bitmap = Await-WinRt ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
$result = Await-WinRt ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])

$lines = @()
foreach ($line in $result.Lines) {
  $words = @()
  foreach ($word in $line.Words) {
    $words += [ordered]@{
      text = $word.Text
      boundingRect = [ordered]@{
        x = $word.BoundingRect.X
        y = $word.BoundingRect.Y
        width = $word.BoundingRect.Width
        height = $word.BoundingRect.Height
      }
    }
  }

  $lines += [ordered]@{
    text = $line.Text
    words = $words
  }
}

try {
  [ordered]@{
    source = $source
    imagePath = $resolved
    language = $engine.RecognizerLanguage.LanguageTag
    text = $result.Text
    lines = $lines
  } | ConvertTo-Json -Depth 8
} finally {
  if ($tempPath -and (Test-Path -LiteralPath $tempPath)) {
    Remove-Item -LiteralPath $tempPath -Force
  }
}
