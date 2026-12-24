abstract final class AppStrings {
  static const appName = 'MediTrack';

  // Welcome
  static const welcomeHeading = 'Your health, your care, your way.';
  static const getStarted = "Let's Get Started ➜";

  // Login
  static const loginHeading = 'Welcome Back';
  static const loginSubtitle = 'Your health journey continues here.';
  static const emailLabel = 'Email address';
  static const emailHint = 'Email address';
  static const passwordHint = 'Password';
  static const forgotPassword = 'Forgot Password?';
  static const login = 'Login';
  static const noAccount = "Don't have an account?";
  static const registerHere = 'Register here';
  static const showPassword = 'Show password';
  static const hidePassword = 'Hide password';

  // Register
  static const registerHeading = 'Create Your Account';
  static const registerSubtitle = 'Start taking better care of your health.';
  static const fullNameHint = 'Full name';
  static const phoneHint = 'Phone number';
  static const confirmPasswordHint = 'Confirm password';
  static const createAccount = 'Create Account';
  static const haveAccount = 'Already have an account?';
  static const loginLink = 'Login';
  static const termsPrefix = 'I agree to the ';
  static const termsOfService = 'Terms of Service';
  static const termsAnd = ' and ';
  static const privacyPolicy = 'Privacy Policy';
  static const termsSemantics = 'Accept Terms of Service and Privacy Policy';
  static const legalComingSoon =
      'This document will be available here once it is published.';
  static const passwordRules =
      'Use at least 8 characters with upper and lower case letters and a number.';
  static const strengthWeak = 'Weak';
  static const strengthFair = 'Fair';
  static const strengthGood = 'Good';
  static const strengthStrong = 'Strong';

  // Forgot / reset password
  static const forgotHeading = 'Forgot Password?';
  static const forgotSubtitle =
      "Don't worry. Enter your registered email address and we'll help you reset your password.";
  static const sendResetLink = 'Send Reset Link';
  static const backToLogin = 'Back to Login';
  static const emailSentHeading = 'Check your email';
  static String emailSentBody(String email) =>
      'If an account exists for $email, we have sent a link to reset your '
      'password. The link expires after a short time, so please use it soon.';
  static const useDifferentEmail = 'Use a different email';
  static const resetHeading = 'Reset Password';
  static const resetSubtitle = 'Choose a new password for your account.';
  static const newPasswordHint = 'New password';
  static const resetPasswordButton = 'Reset Password';
  static const passwordUpdatedHeading = 'Password updated';
  static const passwordUpdatedBody =
      'Your password has been changed. You can now log in with your new password.';
  static const linkInvalidHeading = 'This link is not valid';
  static const linkInvalidBody =
      'The reset link is invalid or has already been used. Please request a new one.';
  static const linkExpiredHeading = 'This link has expired';
  static const linkExpiredBody =
      'For your security, reset links expire after a short time. Please request a new one.';
  static const requestNewLink = 'Request a new link';

  // Validation
  static const emailRequired = 'Please enter your email address.';
  static const emailInvalid = 'Please enter a valid email address.';
  static const passwordRequired = 'Please enter your password.';
  static const nameRequired = 'Please enter your full name.';
  static const nameInvalid = 'Please enter a valid name (letters only).';
  static const phoneRequired = 'Please enter your phone number.';
  static const phoneInvalid =
      'Please enter a valid phone number (10–15 digits).';
  static const passwordWeak =
      'Password needs 8+ characters, upper and lower case letters and a number.';
  static const confirmRequired = 'Please confirm your password.';
  static const passwordsMismatch = 'Passwords do not match.';
  static const termsRequired =
      'Please accept the Terms and Privacy Policy to continue.';

  // Auth errors
  static const errInvalidCredentials =
      'The email or password is incorrect. Please try again.';
  static const errNetwork =
      'Unable to connect. Please check your internet connection and try again.';
  static const errServer =
      'Something went wrong on our side. Please try again shortly.';
  static const errNotConfigured = 'The server connection is not set up yet.';
  static const errEmailTaken =
      'An account with this email already exists. Try logging in instead.';
  static const errInvalidInput =
      'Some of your details were not accepted. Please check them and try again.';
  static const errTooManyRequests =
      'Too many attempts. Please wait a few minutes and try again.';
  static const errInvalidToken = linkInvalidBody;
  static const errExpiredToken = linkExpiredBody;
  static const errUnknown = 'Something went wrong. Please try again.';
}
