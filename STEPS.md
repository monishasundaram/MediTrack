# Dashboard redesign, part 1 (PowerShell, from D:\Tasks\meditrack)

Copy-Item -Recurse -Force .\dashboard_v1\lib\* .\lib\
Remove-Item .\lib\features\dashboard\presentation\widgets\quick_actions.dart
flutter analyze
flutter test

`next_dose_card.dart` is no longer used by the dashboard; it is left in place (delete it if you don't want it).
Existing widget tests that look for "Quick actions", the next-dose card, or "Add medicine"
on the dashboard will fail until updated (send me test\dashboard_screen_test.dart).
