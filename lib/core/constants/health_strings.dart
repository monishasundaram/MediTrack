abstract final class HealthStrings {
  // Navigation
  static const navHome = 'Home';
  static const navMedicines = 'Medicines';
  static const navAppointments = 'Appointments';
  static const navProfile = 'Profile';

  // Dashboard
  static const searchHint = 'Search any medicine with AI';
  static const todaysProgress = "Today's progress";
  static const nothingScheduled = 'Nothing scheduled today';
  static const progressEmptyBody =
      'Your daily progress will appear here once you add a medicine.';
  static const statScheduled = 'Scheduled';
  static const statCompleted = 'Completed';
  static const statRemaining = 'Remaining';
  static const nextMedicine = 'Next medicine';
  static const allCaughtUp = 'All caught up for today';
  static const markTaken = 'Mark taken';
  static const todaysSchedule = "Today's schedule";
  static const noMedicinesToday = 'No medicines scheduled today';
  static const noMedicinesTodayBody =
      'Add a medicine and its daily times to start tracking.';
  static const addFirstMedicine = 'Add your first medicine';
  static const viewAllMedicines = 'View all medicines';
  static const lowStock = 'Low stock';

  // Stock and refills
  static const stockOverview = 'Stock overview';
  static const stockDetails = 'Stock details';
  static const stockAndRefills = 'Stock & refills';
  static const medicineStock = 'Medicine stock';
  static const manageStock = 'Manage stock';
  static const otherMedicines = 'Other medicines';
  static const addRefill = 'Add refill';
  static const editRefill = 'Edit refill';
  static const saveRefill = 'Save refill';
  static const deleteRefill = 'Delete refill';
  static const refillHistory = 'Refill history';
  static const refillsTab = 'Refills';
  static const allChangesTab = 'All changes';
  static const noRefills = 'No refills recorded yet';
  static const refillSaved = 'Refill saved';
  static const refillDeleted = 'Refill deleted';
  static const refillGone = 'This refill no longer exists.';
  static const stockUpdated = 'Stock updated';
  static const refillReminder = 'Refill reminder';
  static const allowNotifications = 'Allow notifications to get this alert';
  static const bottlesManual =
      'Bottles are not reduced when you take a dose. Update them yourself.';
  static String runningLow(int n) => n == 0
      ? 'No medicines running low'
      : n == 1
      ? '1 medicine running low'
      : '$n medicines running low';
  static const upcomingAppointments = 'Upcoming appointments';
  static const noAppointments = 'No upcoming appointments';
  static const scheduleAppointment = 'Schedule appointment';
  static const seeAll = 'See all';
  static const quickActions =
      'Quick actions'; // no longer shown on the dashboard
  static const addMedicine = 'Add medicine';
  static const addAppointment = 'Add appointment';
  static const notifications = 'Notifications';
  static const profile = 'Profile';
  static const retry = 'Try again';

  // Health overview
  static const healthOverview = 'Health overview';
  static const myMedicinesHint = 'Manage your saved medicines';
  static const healthRecords = 'Health records';
  static const healthRecordsHint = 'Prescriptions and documents';
  static const comingSoon = 'Coming soon';

  // Dose actions
  static const doseTaken = 'Mark as taken';
  static const doseSkip = 'Skip this dose';
  static const doseUndo = 'Undo';

  // Medicines
  static const myMedicines = 'My medicines';
  static const noMedicines = 'No medicines yet';
  static const noMedicinesBody =
      'Add your first medicine to start tracking doses and stock.';
  static const medicineDetails = 'Medicine details';
  static const refill = 'Update stock';
  static const deleteMedicine = 'Delete medicine';
  static const deleteMedicineBody =
      'This removes the medicine and its schedule. This cannot be undone.';
  static const medicineAdded = 'Medicine added';
  static const editMedicine = 'Edit medicine';
  static const medicineUpdated = 'Medicine updated';
  static const saveMedicine = 'Save medicine';
  static const saveChanges = 'Save changes';
  static const medicineDeleted = 'Medicine deleted';

  // Appointments
  static const noAppointmentsBody = 'Add a doctor visit so you never miss it.';
  static const appointmentDetails = 'Appointment details';
  static const deleteAppointment = 'Delete appointment';
  static const deleteAppointmentBody =
      'This appointment will be removed. This cannot be undone.';
  static const appointmentAdded = 'Appointment added';
  static const appointmentUpdated = 'Appointment updated';
  static const editAppointment = 'Edit appointment';
  static const saveAppointment = 'Save appointment';
  static const cancelAppointment = 'Cancel appointment';
  static const cancelAppointmentBody =
      'It stays in your history and its reminders are removed.';
  static const keepIt = 'Go back';
  static const markCompleted = 'Mark completed';
  static const markScheduled = 'Mark as scheduled';
  static const allAppointments = 'All appointments';
  static const appointmentHistory = 'History';
  static const nextAppointment = 'Next appointment';
  static const later = 'Later';
  static const searchDoctor = 'Search by doctor';
  static const filters = 'Filters';
  static const applyFilters = 'Apply';
  static const clearFilters = 'Clear';
  static const noMatches = 'No appointments match';
  static const noAppointmentsHere = 'Nothing here yet';
  static const loadMore = 'Load more';
  static String upcomingCount(int n) =>
      n == 1 ? '1 upcoming appointment' : '$n upcoming appointments';
  static const appointmentDeleted = 'Appointment deleted';

  // Notifications
  static const noNotifications = 'You are all caught up';
  static const noNotificationsBody = 'Reminders and alerts will appear here.';
  static const markAllRead = 'Mark all read';

  // Profile
  static const logout = 'Log out';
  static const logoutConfirm = 'Log out of MediTrack?';
  static const cancel = 'Cancel';
  static const delete = 'Delete';
  static const save = 'Save';

  // Schedule, reminders and history
  static const openSchedule = 'Open schedule';
  static const history = 'Dose history';
  static const adherence = 'Adherence';
  static const doseDetails = 'Dose details';
  static const doseSnooze = 'Snooze';
  static const snoozeTitle = 'Remind me again in';
  static const snoozeWhenDue = 'Snooze is available once the dose is due.';
  static const onlyTodayActions = "Only today's doses can be changed.";
  static const listOutOfDate = 'The day changed. The list has been refreshed.';
  static const doseNotFound = 'Dose not found';
  static const doseNotFoundBody =
      'The medicine may have been changed, paused or deleted.';
  static const noHistory = 'No dose history yet';
  static const noHistoryBody = 'Taken, skipped and missed doses appear here.';
  static const rangeTooLong = 'Choose a range of at most 92 days.';
  static const trackingNotice =
      'MediTrack records what you do. It is not medical advice. For a missed or '
      'skipped dose, ask your doctor or pharmacist.';
  static const remindersOff =
      'Reminders are off. Allow notifications to get them.';
  static const remindersInexact =
      'Reminders may arrive late. Allow exact alarms for on-time reminders.';
  static const remindersSettingsHint =
      'Allow notifications for MediTrack in your phone settings.';
  static const allowReminders = 'Allow';
  static const pauseMedicine = 'Pause medicine';
  static const pauseMedicineBody =
      'Scheduling and reminders stop. The medicine and its history are kept.';
  static const pause = 'Pause';
  static const resume = 'Resume';
  static const pausedMedicines = 'Paused medicines';
  static const medicinePaused = 'Medicine paused';

  // Health documents
  static const uploadDocument = 'Upload document';
  static const upload = 'Upload';
  static const chooseFile = 'Choose file';
  static const takePhoto = 'Take photo';
  static const fileRules = 'PDF, JPG or PNG, up to 10 MB';
  static const chooseFileFirst = 'Choose a file or take a photo first.';
  static const onlyPdfAndImages = 'Only PDF, JPG and PNG files are allowed.';
  static const fileEmpty = 'The file is empty.';
  static const fileTooLarge = 'The file is larger than 10 MB.';
  static const cannotOpenFile = 'The file or camera could not be opened.';
  static const cannotPreview = 'This file cannot be previewed.';
  static const documentUploaded = 'Document uploaded';
  static const documentDetails = 'Document details';
  static const editDocument = 'Edit document';
  static const documentUpdated = 'Document updated';
  static const preview = 'Preview';
  static const download = 'Download';
  static const documentSaved = 'Copy saved';
  static const deleteDocument = 'Delete document';
  static const deleteDocumentBody =
      'The document and its file will be permanently deleted.';
  static const documentDeleted = 'Document deleted';
  static const noDocuments = 'No documents yet';
  static const noDocumentsBody =
      'Upload a prescription or report to keep it with your medicines.';
  static const noMatchingDocuments = 'No matching documents';
  static const recentUploads = 'Recent uploads';
  static const allDocuments = 'All documents';

  static const sessionExpired =
      'Your session has expired. Please sign in again.';
}
