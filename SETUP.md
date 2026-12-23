# MediTrack – Step 1 setup

1. Create the project (name must be `meditrack`):
   flutter create --org com.meditrack --project-name meditrack meditrack
   cd meditrack

2. Add dependencies:
   flutter pub add flutter_riverpod go_router google_fonts flutter_secure_storage

3. Copy `lib/`, `test/` and `assets/` from this pack into the project
   (replace the generated lib/main.dart and test/widget_test.dart – delete widget_test.dart).

4. In pubspec.yaml under `flutter:` add:
     assets:
       - assets/images/

5. Put YOUR logo at: assets/images/meditrack_logo.png  (square PNG)

6. Android: in android/app/build.gradle(.kts) set minSdk to 23
   (required by flutter_secure_storage).

7. Run:
   flutter pub get
   flutter analyze
   flutter test
   flutter run
