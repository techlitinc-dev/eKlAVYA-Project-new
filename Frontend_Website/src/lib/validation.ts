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

export interface PasswordStrength {
  minLength: boolean;
  uppercase: boolean;
  lowercase: boolean;
  number: boolean;
  special: boolean;
  score: number;
  isStrong: boolean;
  label: 'Weak' | 'Fair' | 'Strong';
}

export const STRONG_PASSWORD_MESSAGE =
  'Set a strong password (min. 8 characters with uppercase, lowercase, number, and special character).';

export const getPasswordStrength = (password: string): PasswordStrength => {
  const minLength = password.length >= 8;
  const uppercase = /[A-Z]/.test(password);
  const lowercase = /[a-z]/.test(password);
  const number = /\d/.test(password);
  const special = /[^A-Za-z0-9\s]/.test(password);
  const score = [minLength, uppercase, lowercase, number, special].filter(Boolean).length;
  const isStrong = score === 5;
  const label: 'Weak' | 'Fair' | 'Strong' = isStrong ? 'Strong' : score >= 3 ? 'Fair' : 'Weak';
  return { minLength, uppercase, lowercase, number, special, score, isStrong, label };
};
