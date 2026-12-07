/**
 * Shared auth-form validation helpers.
 *
 * Syntax-level email check kept in sync with the backend validator
 * (Backend/models/login_models.py ChildLoginRequest.validate_email_format):
 * requires a local part, '@', and a dotted domain — so auto-generated
 * student domains like `user@mentor-ai.local` remain valid while
 * usernames, 'user@gmail', '@gmail.com', and 'user.com' are rejected.
 */
export const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export const EMAIL_ERROR_MESSAGE = 'Please enter a valid email address.';

export const isValidEmail = (value: string): boolean =>
  EMAIL_PATTERN.test(value.trim());

export const normalizeEmail = (value: string): string =>
  value.trim().toLowerCase();
