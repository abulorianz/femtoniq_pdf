# Makes two files with made-up names for the tests, on a computer with Word and Excel:
#
#     irm https://raw.githubusercontent.com/abulorianz/femtoniq_pdf/main/tool/office_samples.ps1 | iex
#
# They go into a new folder on the desktop. No other file is touched. The letters are
# written with their codes, as older PowerShells misread them in a file.
& {
$ErrorActionPreference = 'Stop'
function T($s) { [regex]::Unescape($s) }
# Gives Excel all cells at once. `$range.Value2 = ...` does not work: PowerShell keeps
# the type of the first value of a session, and then takes no other.
function Fill($range, $cells) {
  $values = [Array]::CreateInstance([object], 1)
  $values[0] = $cells
  $set = [Reflection.BindingFlags]::SetProperty
  $null = [System.__ComObject].InvokeMember('Value2', $set, $null, $range, $values)
}
$dir = Join-Path ([Environment]::GetFolderPath('Desktop')) 'pdf-samples'
$null = New-Item -ItemType Directory -Force $dir
$head = @((T '\u062a'), (T '\u0627\u0644\u0645\u0627\u062f\u0629'), (T '\u0627\u0644\u0643\u0645\u064a\u0629'), (T '\u0627\u0644\u0645\u0628\u0644\u063a'))
$items = @((T '\u0634\u0627\u0634\u0629 27 \u0628\u0648\u0635\u0629'), (T '\u0644\u0648\u062d\u0629 \u0645\u0641\u0627\u062a\u064a\u062d \u0639\u0631\u0628\u064a\u0629'), (T '\u06a9\u06c6\u0645\u067e\u06cc\u0648\u062a\u06d5\u0631\u06cc \u062f\u06d5\u0633\u062a\u06cc'), (T '\u0643\u064a\u0628\u0644 \u0637\u0648\u064a\u0644 \u064a\u0633\u062a\u062e\u062f\u0645 \u0644\u0644\u0623\u062c\u0647\u0632\u0629 \u0627\u0644\u062c\u062f\u064a\u062f\u0629 \u0645\u0639 \u0636\u0645\u0627\u0646 \u0633\u0646\u0629 \u0643\u0627\u0645\u0644\u0629 \u0645\u0646 \u0627\u0644\u0648\u0643\u064a\u0644'), (T 'HP LaserJet 1020'))
$title = (T '\u0643\u0634\u0641 \u0645\u0648\u0627\u062f \u062a\u062c\u0631\u064a\u0628\u064a')
$total = (T '\u0627\u0644\u0645\u062c\u0645\u0648\u0639')
$rows = 40

try {
  $word = New-Object -ComObject Word.Application
  $word.DisplayAlerts = 0
  $doc = $word.Documents.Add()
  $sel = $word.Selection
  $sel.ParagraphFormat.ReadingOrder = 0
  $sel.TypeText($title)
  $sel.TypeParagraph()
  $t = $doc.Tables.Add($sel.Range, $rows + 2, 4)
  $t.TableDirection = 0
  $t.Borders.Enable = 1
  $t.Rows.Item(1).HeadingFormat = -1
  for ($c = 1; $c -le 4; $c++) { $t.Cell(1, $c).Range.Text = $head[$c - 1] }
  for ($r = 1; $r -le $rows; $r++) {
    $t.Cell($r + 1, 1).Range.Text = "$r"
    $t.Cell($r + 1, 2).Range.Text = $items[$r % 5]
    $t.Cell($r + 1, 3).Range.Text = "$($r * 2)"
    $t.Cell($r + 1, 4).Range.Text = "$r,500"
  }
  $t.Cell($rows + 2, 1).Merge($t.Cell($rows + 2, 3))
  $t.Cell($rows + 2, 1).Range.Text = $total
  $t.Cell($rows + 2, 2).Range.Text = '840,000'
  $null = $sel.EndKey(6)
  $sel.TypeParagraph()
  $p = $doc.Tables.Add($sel.Range, 5, 3)
  $p.TableDirection = 0
  $p.Borders.Enable = 0
  for ($r = 1; $r -le 5; $r++) {
    $p.Cell($r, 1).Range.Text = "INV-$(1000 + $r)"
    $p.Cell($r, 2).Range.Text = "2026/12/0$r"
    $p.Cell($r, 3).Range.Text = "$($r * 25),000"
  }
  $doc.ExportAsFixedFormat((Join-Path $dir 'word_table.pdf'), 17, $false, 0, 0, 1, 1, 0, $false)
  $doc.Saved = $true
  $doc.Close()
  Write-Host 'Word: OK' -ForegroundColor Green
} catch { Write-Host "Word: $_" -ForegroundColor Red }
finally { if ($word) { $word.Quit() } }

try {
  $excel = New-Object -ComObject Excel.Application
  $excel.DisplayAlerts = $false
  $book = $excel.Workbooks.Add()
  $s = $book.Worksheets.Item(1)
  $s.DisplayRightToLeft = $true
  $cells = [Array]::CreateInstance([object], 61, 4)
  for ($c = 0; $c -lt 4; $c++) { $cells[0, $c] = [string]$head[$c] }
  for ($r = 1; $r -le 60; $r++) {
    $cells[$r, 0] = $r
    $cells[$r, 1] = [string]$items[$r % 5]
    $cells[$r, 2] = $r * 2
    $cells[$r, 3] = $r * 12500
  }
  $range = $s.Range('A1:D61')
  Fill $range $cells
  $s.Range('D2:D61').NumberFormat = '#,##0'
  $s.Range('A1:D61').Borders.LineStyle = 1
  $null = $s.Columns.AutoFit()
  try { $s.PageSetup.PrintTitleRows = '$1:$1' } catch { Write-Host 'Excel: no printer, headings are not repeated' }
  $n = $book.Worksheets.Add([Type]::Missing, $s)
  $n.DisplayRightToLeft = $true
  $cells = [Array]::CreateInstance([object], 12, 3)
  for ($r = 1; $r -le 12; $r++) {
    $cells[($r - 1), 0] = [string]$items[$r % 5]
    $cells[($r - 1), 1] = $r
    $cells[($r - 1), 2] = $r * 1250
  }
  $range = $n.Range('A1:C12')
  Fill $range $cells
  $null = $n.Columns.AutoFit()
  $book.ExportAsFixedFormat(0, (Join-Path $dir 'excel_table.pdf'), 0, $false)
  $book.Close($false)
  Write-Host 'Excel: OK' -ForegroundColor Green
} catch { Write-Host "Excel: $_" -ForegroundColor Red }
finally { if ($excel) { $excel.Quit() } }

Write-Host "Folder: $dir"
Invoke-Item $dir
}
