$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$appRoot = Join-Path $projectRoot 'StudentOrganizer'
$files = @(
 'Base.lproj/Main.storyboard', 'Base.lproj/LaunchScreen.storyboard',
 'Info.plist', 'StudentOrganizer.xcdatamodeld/.xccurrentversion',
 'StudentOrganizer.xcdatamodeld/StudentOrganizer.xcdatamodel/contents'
)
foreach ($file in $files) { [xml]$parsed = Get-Content -Raw -LiteralPath (Join-Path $appRoot $file) }
[xml]$scheme = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'StudentOrganizer.xcodeproj/xcshareddata/xcschemes/StudentOrganizer.xcscheme')
[xml]$sb = Get-Content -Raw -LiteralPath (Join-Path $appRoot 'Base.lproj/Main.storyboard')
$ids = @{}
foreach ($node in $sb.SelectNodes('//*[@id]')) {
 if ($ids.ContainsKey($node.id)) { throw "Duplicate storyboard ID: $($node.id)" }
 $ids[$node.id] = $node
}
foreach ($node in $sb.SelectNodes('//*[@destination or @firstItem or @secondItem or @textLabel or @detailTextLabel or @tableViewCell]')) {
 foreach ($attr in @('destination','firstItem','secondItem','textLabel','detailTextLabel','tableViewCell')) {
  $ref = $node.GetAttribute($attr)
  if ($ref -and !$ids.ContainsKey($ref)) { throw "Dangling storyboard $attr = $ref" }
 }
}
if ($sb.document.initialViewController -ne 'navigation') { throw 'Navigation must be initial.' }
if ($sb.SelectNodes('//scene').Count -ne 7) { throw 'Expected navigation plus six app screens.' }
foreach ($node in $sb.SelectNodes('//*[@customClass]')) {
 $codeFile = Join-Path $appRoot ($node.customClass + '.swift')
 $source = Get-Content -Raw -LiteralPath $codeFile
 foreach ($match in [regex]::Matches($source, '@IBOutlet\s+weak\s+var\s+(\w+)')) {
  $property = $match.Groups[1].Value
  if (!$node.SelectSingleNode("connections/outlet[@property='$property']")) { throw "Missing outlet $($node.customClass).$property" }
 }
 foreach ($outlet in $node.SelectNodes('connections/outlet')) {
  if ($source -notmatch ('@IBOutlet\s+weak\s+var\s+' + [regex]::Escape($outlet.property) + '\b')) { throw "Unknown outlet $($outlet.property)" }
 }
}
foreach ($action in $sb.SelectNodes('//action')) {
 $controller = $ids[$action.destination]
 $source = Get-Content -Raw -LiteralPath (Join-Path $appRoot ($controller.customClass + '.swift'))
 $name = $action.selector.TrimEnd(':')
 if ($source -notmatch ('@IBAction\s+func\s+' + [regex]::Escape($name) + '\b')) { throw "Unknown action $name" }
}
$expected = @{
 ShowTasksSegue = @('subjects','tasks')
 ShowTaskFormSegue = @('tasks','taskform')
 ShowNotesSegue = @('tasks','notes')
 ShowNoteFormSegue = @('notes','noteform')
 ShowNoteDetailSegue = @('notes','notedetail')
}
foreach ($name in $expected.Keys) {
 $sg = $sb.SelectNodes("//segue[@identifier='$name']")
 if ($sg.Count -ne 1) { throw "Expected one segue $name" }
 if ($sg[0].destination -ne $expected[$name][1] -or $sg[0].ParentNode.ParentNode.id -ne $expected[$name][0] -or $sg[0].kind -ne 'show') { throw "Wrong manual segue $name" }
}
foreach ($pair in @(@('SubjectCell','tableViewCell'),@('TaskCell','tableViewCell'),@('NoteCell','collectionViewCell'))) {
 if ($sb.SelectNodes("//$($pair[1])[@reuseIdentifier='$($pair[0])']").Count -ne 1) { throw "Incorrect reuse identifier $($pair[0])" }
}
if ($sb.SelectSingleNode('//collectionViewFlowLayout').HasAttribute('estimatedItemSize')) { throw 'Estimated cell sizing must be disabled.' }
[xml]$model = Get-Content -Raw -LiteralPath (Join-Path $appRoot 'StudentOrganizer.xcdatamodeld/StudentOrganizer.xcdatamodel/contents')
if ($model.model.entity.Count -ne 3) { throw 'Expected three entities.' }
foreach ($entity in $model.model.entity) {
 if ($entity.codeGenerationType -ne 'class') { throw 'Model must use Class Definition.' }
 foreach ($rel in $entity.relationship) {
  $inverse = $model.SelectSingleNode("/model/entity[@name='$($rel.destinationEntity)']/relationship[@name='$($rel.inverseName)']")
  if (!$inverse -or $inverse.destinationEntity -ne $entity.name -or $inverse.inverseName -ne $rel.name) { throw "Bad inverse $($entity.name).$($rel.name)" }
  $rule = if ($entity.name -eq 'Subject') {'Cascade'} else {'Nullify'}
  if ($rel.deletionRule -ne $rule) { throw "Wrong deletion rule $($entity.name).$($rel.name)" }
 }
}
$photo = $model.SelectSingleNode('/model/entity[@name="Note"]/attribute[@name="photoData"]')
if ($photo.attributeType -ne 'Binary' -or $photo.optional -ne 'YES' -or $photo.allowsExternalBinaryDataStorage -ne 'YES') { throw 'Incorrect photo storage configuration.' }
$icon = Join-Path $appRoot 'Assets.xcassets/AppIcon.appiconset/AppIcon.png'
if (!(Test-Path -LiteralPath $icon)) { throw 'Missing app icon.' }
Write-Output "PASS: XML syntax; seven scenes; all ID references; outlets and actions; five manual Show segues; three reuse identifiers; model codegen, inverses and delete rules; photo storage; app icon."
Write-Output 'NOT RUN: ibtool, momc, Swift compilation, layout rendering, simulator, or physical device.'
