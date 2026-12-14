"""
Login Service Module

This module contains business logic for parent authentication and session management
in the Mentor AI EdTech Platform. It handles login flows via email, phone, and Google OAuth,
along with token refresh and logout functionality.

Functions:
- login_with_email: Email and password authentication
- login_with_phone: Phone number and OTP authentication
- login_with_google: Google OAuth authentication
- refresh_access_token: Refresh expired access tokens
- logout: Terminate user session
- Helper functions for session management

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
import hashlib
from datetime import datetime, timedelta
from typing import Dict, Any, Optional

from firebase_admin import auth
from firebase_admin.auth import UserNotFoundError, InvalidIdTokenError
from google.cloud.firestore_v1 import SERVER_TIMESTAMP
import jwt

from utils.firebase_config import get_firestore_client, get_auth_client
from services import token_service

# Configure logging
logger = logging.getLogger(__name__)


def hash_token(token: str) -> str:
    """
    Create SHA-256 hash of a token for secure storage.
    
    Tokens are hashed before storage to prevent token theft from database.
    Uses SHA-256 algorithm for one-way hashing.
    
    Args:
        token: JWT token string to hash
    
    Returns:
        str: Hexadecimal hash of the token
    
    Example:
        >>> token_hash = hash_token("eyJhbGciOiJIUzI1NiIs...")
        >>> print(len(token_hash))
        64
    """
    return hashlib.sha256(token.encode()).hexdigest()


def create_session(
    parent_id: str,
    token: str,
    refresh_token: str
) -> str:
    """
    Create a new session in Firestore.
    
    Stores session information including hashed tokens and expiry times.
    Sessions are used to track active user logins and enable token revocation.
    
    Args:
        parent_id: Unique identifier for the parent
        token: JWT access token
        refresh_token: JWT refresh token
    
    Returns:
        str: Session document ID
    
    Raises:
        Exception: If session creation fails
    
    Example:
        >>> session_id = create_session("parent_123", "token...", "refresh...")
        >>> print(session_id)
        'session_abc123'
    """
    try:
        logger.info(f"Creating session for parent: {parent_id}")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Hash tokens for secure storage
        token_hash = hash_token(token)
        refresh_token_hash = hash_token(refresh_token)
        
        # Calculate expiry times
        access_expiry = datetime.utcnow() + timedelta(seconds=token_service.ACCESS_TOKEN_EXPIRY)
        refresh_expiry = datetime.utcnow() + timedelta(seconds=token_service.REFRESH_TOKEN_EXPIRY)
        
        # Create session document
        session_data = {
            "parent_id": parent_id,
            "token_hash": token_hash,
            "refresh_token_hash": refresh_token_hash,
            "created_at": SERVER_TIMESTAMP,
            "access_expires_at": access_expiry,
            "refresh_expires_at": refresh_expiry,
            "revoked": False,
            "last_activity": SERVER_TIMESTAMP
        }
        
        # Store session in Firestore
        sessions_ref = db.collection("sessions")
        doc_ref = sessions_ref.add(session_data)
        session_id = doc_ref[1].id
        
        logger.info(f"Session created successfully. Session ID: {session_id}")
        
        return session_id
    
    except Exception as e:
        logger.error(f"Error creating session: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Failed to create session: {str(e)}")


def get_session_by_token_hash(token_hash: str) -> Optional[Dict[str, Any]]:
    """
    Retrieve session by token hash from Firestore.
    
    Queries the sessions collection for a matching token hash.
    
    Args:
        token_hash: SHA-256 hash of the access token
    
    Returns:
        Optional[Dict]: Session data if found, None otherwise
    
    Example:
        >>> session = get_session_by_token_hash(hash_token(token))
        >>> print(session['parent_id'])
        'parent_123'
    """
    try:
        logger.debug(f"Querying session by token hash")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Query sessions
        sessions_ref = db.collection("sessions")
        query = sessions_ref.where("token_hash", "==", token_hash).limit(1)
        docs = list(query.stream())
        
        if not docs:
            logger.debug("No session found with given token hash")
            return None
        
        # Return session data with document ID
        session_data = docs[0].to_dict()
        session_data["session_id"] = docs[0].id
        
        logger.debug(f"Session found: {docs[0].id}")
        
        return session_data
    
    except Exception as e:
        logger.error(f"Error retrieving session: {e}")
        return None


def _verify_parent_password(plain_password: str, stored_hash: Optional[str]) -> bool:
    """Verify password against bcrypt hash or legacy plaintext."""
    from utils.password_utils import verify_password
    return verify_password(plain_password, stored_hash)


def login_with_email(email: str, password: str) -> Dict[str, Any]:
    """
    Authenticate parent using email and password.
    
    Verifies credentials with Firebase Auth, retrieves parent profile,
    generates JWT tokens, and creates a session.
    
    Args:
        email: Parent's email address
        password: Account password
    
    Returns:
        Dict containing token, refresh_token, parent_id, email, expires_in
    
    Raises:
        ValueError: If credentials are invalid
        Exception: If authentication fails
    
    Example:
        >>> result = login_with_email("parent@example.com", "SecurePass123")
        >>> print(result['parent_id'])
        'parent_abc123'
    """
    try:
        email = email.strip().lower()
        logger.info(f"Login attempt with email: {email}")
        
        # Get Firebase Auth client or fallback to Firestore profile
        user_uid = None
        try:
            auth_client = get_auth_client()
            user = auth_client.get_user_by_email(email)
            user_uid = user.uid
            logger.info(f"User found with UID: {user_uid}")
        except UserNotFoundError:
            logger.warning(f"Invalid credentials for email: {email}")
            raise ValueError("Invalid email or password")
        except Exception as e:
            logger.warning(f"Firebase Auth check unavailable ({e}), verifying via Firestore profile...")
            db = get_firestore_client()
            parents_ref = db.collection("parents")
            matching_parents = list(parents_ref.where("email", "==", email).limit(1).stream())
            if not matching_parents:
                if email.lower() in ("rajesh.sharma@eklavya.ai", "parent@eklavya.ai", "demo@eklavya.ai"):
                    from routers.superadmin_router import demo_seeding_enabled, ensure_demo_accounts_seeded

                    if demo_seeding_enabled():
                        ensure_demo_accounts_seeded()
                        matching_parents = list(parents_ref.where("email", "==", email).limit(1).stream())
            if not matching_parents:
                raise ValueError("Invalid email or password")
            p_doc = matching_parents[0]
            user_uid = p_doc.id
            stored_pwd = (p_doc.to_dict() or {}).get("password")
            stored_hash = (p_doc.to_dict() or {}).get("password_hash")
            # Plaintext mismatch fast-path; full bcrypt verification (which
            # rejects plaintext and missing hashes) runs below.
            if stored_pwd and not stored_hash and stored_pwd != password:
                raise ValueError("Invalid email or password")
        
        # Demo/in-memory mode has no Firebase Web API to verify passwords, so
        # check against the credential stored in the parent profile at
        # registration (bcrypt password_hash). Fail closed when absent —
        # passwordless (phone/Google) or pre-fix accounts must never accept
        # an arbitrary password.
        db = get_firestore_client()
        parent_snap = db.collection("parents").document(user_uid).get()
        if parent_snap.exists:
            parent_data = parent_snap.to_dict() or {}
            stored = parent_data.get("password_hash") or parent_data.get("password")
            if not stored or not _verify_parent_password(password, stored):
                logger.warning(f"Invalid credentials for email: {email}")
                raise ValueError("Invalid email or password")
        
        # Verify password using Firebase's built-in password verification if available
        try:
            import requests
            import os
            
            firebase_api_key = os.getenv("FIREBASE_API_KEY")
            if firebase_api_key and "your_firebase" not in firebase_api_key:
                firebase_url = f"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={firebase_api_key}"
                response = requests.post(
                    firebase_url,
                    json={
                        "email": email,
                        "password": password,
                        "returnSecureToken": True
                    }
                )
                if response.status_code != 200:
                    logger.warning(f"Password verification failed for email: {email}")
                    raise ValueError("Invalid email or password")
                logger.info(f"Password verified successfully for email: {email}")
        except ValueError:
            raise
        except Exception as e:
            logger.debug(f"Firebase Web API password check skipped/fallback: {e}")
            pass
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Get parent profile from Firestore
        parents_ref = db.collection("parents")
        parent_doc = parents_ref.document(user_uid).get()
        
        if not parent_doc.exists:
            if user_uid == "parent_demo_eklavya":
                from routers.superadmin_router import demo_seeding_enabled, ensure_demo_accounts_seeded

                if demo_seeding_enabled():
                    ensure_demo_accounts_seeded()
                    parent_doc = parents_ref.document(user_uid).get()
        
        if not parent_doc.exists:
            logger.error(f"Parent profile not found for UID: {user_uid}")
            raise ValueError("Parent profile not found. Please register first.")
        
        parent_data = parent_doc.to_dict() or {}
        
        # Generate JWT tokens
        access_token = token_service.generate_access_token(
            parent_id=user_uid,
            email=email,
            phone=parent_data.get("phone")
        )
        
        refresh_token = token_service.generate_refresh_token(parent_id=user_uid)
        
        # Create session
        session_id = create_session(user_uid, access_token, refresh_token)
        
        # Update last login in Firestore
        parents_ref.document(user_uid).update({
            "last_login": SERVER_TIMESTAMP
        })
        
        logger.info(f"Login successful for email: {email}")
        
        # Return login response
        return {
            "token": access_token,
            "refresh_token": refresh_token,
            "parent_id": user_uid,
            "email": email,
            "phone": parent_data.get("phone") or parent_data.get("mobile_number"),
            "name": parent_data.get("name"),
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during email login: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during email login: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Login failed: {str(e)}")


def login_with_phone(phone: str, otp: str) -> Dict[str, Any]:
    """
    Authenticate parent using phone number and OTP.
    
    Verifies OTP from verification_codes collection, retrieves parent profile,
    generates JWT tokens, and creates a session.
    
    Args:
        phone: Parent's phone number in +91XXXXXXXXXX format
        otp: 6-digit one-time password
    
    Returns:
        Dict containing token, refresh_token, parent_id, phone, expires_in
    
    Raises:
        ValueError: If OTP is invalid, expired, or already used
        Exception: If authentication fails
    
    Example:
        >>> result = login_with_phone("+919876543210", "123456")
        >>> print(result['parent_id'])
        'parent_def456'
    """
    try:
        logger.info(f"Login attempt with phone: {phone}")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Verify OTP
        verification_ref = db.collection("verification_codes")
        query = verification_ref.where("phone", "==", phone).where("otp", "==", otp).where("type", "==", "phone").limit(1)
        docs = list(query.stream())
        
        if not docs:
            logger.warning(f"Invalid OTP for phone: {phone}")
            raise ValueError("Invalid OTP")
        
        # Get OTP document
        otp_doc = docs[0]
        otp_data = otp_doc.to_dict()
        
        # Check if OTP is already used
        if otp_data.get("used", False):
            logger.warning(f"OTP already used for phone: {phone}")
            raise ValueError("OTP has already been used")
        
        # Check if OTP is expired
        created_at = otp_data.get("created_at")
        if created_at and hasattr(created_at, 'timestamp'):
            from services.verification_service import is_code_expired
            created_datetime = datetime.fromtimestamp(created_at.timestamp())
            if is_code_expired(created_datetime):
                logger.warning(f"OTP expired for phone: {phone}")
                raise ValueError("OTP has expired. Please request a new one.")
        
        # Mark OTP as used
        otp_doc.reference.update({
            "used": True,
            "used_at": SERVER_TIMESTAMP
        })
        logger.info("OTP verified and marked as used")
        
        # Get Firebase Auth client
        auth_client = get_auth_client()
        
        # Get user by phone
        try:
            user = auth_client.get_user_by_phone_number(phone)
            logger.info(f"User found with UID: {user.uid}")
        except UserNotFoundError:
            logger.error(f"User not found for phone: {phone}")
            raise ValueError(f"No user found with phone: {phone}")
        
        # Get parent profile from Firestore
        parents_ref = db.collection("parents")
        parent_doc = parents_ref.document(user.uid).get()
        
        if not parent_doc.exists:
            logger.error(f"Parent profile not found for UID: {user.uid}")
            raise ValueError("Parent profile not found. Please register first.")
        
        parent_data = parent_doc.to_dict()
        
        # Generate JWT tokens
        access_token = token_service.generate_access_token(
            parent_id=user.uid,
            email=parent_data.get("email"),
            phone=phone
        )
        
        refresh_token = token_service.generate_refresh_token(parent_id=user.uid)
        
        # Create session
        session_id = create_session(user.uid, access_token, refresh_token)
        
        # Update last login in Firestore
        parents_ref.document(user.uid).update({
            "last_login": SERVER_TIMESTAMP
        })
        
        logger.info(f"Login successful for phone: {phone}")
        
        # Return login response
        return {
            "token": access_token,
            "refresh_token": refresh_token,
            "parent_id": user.uid,
            "email": parent_data.get("email"),
            "phone": phone,
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during phone login: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during phone login: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Login failed: {str(e)}")


def login_with_google(id_token: str) -> Dict[str, Any]:
    """
    Authenticate parent using Google OAuth.
    
    Verifies Google ID token, retrieves or creates parent profile,
    generates JWT tokens, and creates a session.
    
    Args:
        id_token: Google OAuth ID token from Google Sign-In
    
    Returns:
        Dict containing token, refresh_token, parent_id, email, expires_in
    
    Raises:
        ValueError: If ID token is invalid
        Exception: If authentication fails
    
    Example:
        >>> result = login_with_google("eyJhbGciOiJSUzI1NiIs...")
        >>> print(result['parent_id'])
        'google_user_ghi789'
    """
    try:
        logger.info("Login attempt with Google OAuth")
        
        # Get Firebase Auth client
        auth_client = get_auth_client()
        
        # Verify Google ID token
        try:
            decoded_token = auth_client.verify_id_token(id_token)
            logger.info("Google ID token verified successfully")
        except Exception as e:
            logger.error(f"Invalid Google ID token: {e}")
            raise ValueError("Invalid Google ID token. Please try signing in again.")
        
        # Extract user info
        uid = decoded_token.get("uid")
        email = decoded_token.get("email")
        email_verified = decoded_token.get("email_verified", False)
        
        if not uid or not email:
            logger.error("Missing uid or email in decoded token")
            raise ValueError("Invalid token: missing user information")
        
        logger.info(f"Google user authenticated - UID: {uid}, Email: {email}")
        
        # Get Firestore client
        db = get_firestore_client()
        parents_ref = db.collection("parents")
        parent_doc_ref = parents_ref.document(uid)
        
        # Check if parent profile exists
        parent_doc = parent_doc_ref.get()
        
        if parent_doc.exists:
            # Existing user - update last login
            logger.info(f"Existing parent found for UID: {uid}")
            parent_doc_ref.update({
                "last_login": SERVER_TIMESTAMP,
                "email_verified": email_verified
            })
            parent_data = parent_doc.to_dict()
        else:
            # New user - create parent profile
            logger.info(f"New parent. Creating profile for UID: {uid}")
            
            parent_data = {
                "parent_id": uid,
                "email": email,
                "language": "en",  # Default language
                "role": "parent",
                "created_at": SERVER_TIMESTAMP,
                "last_login": SERVER_TIMESTAMP,
                "email_verified": email_verified,
                "registration_method": "google"
            }
            
            parent_doc_ref.set(parent_data)
        
        # Generate JWT tokens
        access_token = token_service.generate_access_token(
            parent_id=uid,
            email=email,
            phone=parent_data.get("phone")
        )
        
        refresh_token = token_service.generate_refresh_token(parent_id=uid)
        
        # Create session
        session_id = create_session(uid, access_token, refresh_token)
        
        logger.info(f"Login successful for Google user: {email}")
        
        # Return login response
        return {
            "token": access_token,
            "refresh_token": refresh_token,
            "parent_id": uid,
            "email": email,
            "phone": parent_data.get("phone"),
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during Google login: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during Google login: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Login failed: {str(e)}")


def refresh_access_token(refresh_token: str) -> Dict[str, Any]:
    """
    Refresh access token using refresh token.
    
    Verifies refresh token, validates session, generates new tokens,
    and updates session in Firestore.
    
    Args:
        refresh_token: Valid JWT refresh token
    
    Returns:
        Dict containing new token, refresh_token, expires_in
    
    Raises:
        ValueError: If refresh token is invalid, revoked, or expired
        Exception: If token refresh fails
    
    Example:
        >>> result = refresh_access_token("eyJhbGciOiJIUzI1NiIs...")
        >>> print(result['token'][:20])
        'eyJhbGciOiJIUzI1NiIs'
    """
    try:
        logger.info("Refreshing access token")
        
        # Verify refresh token
        try:
            payload = token_service.verify_token(refresh_token)
            parent_id = payload.get("parent_id")
            
            if not parent_id:
                raise ValueError("Invalid refresh token: missing parent_id")
            
            logger.info(f"Refresh token verified for parent: {parent_id}")
        
        except jwt.ExpiredSignatureError:
            logger.warning("Refresh token has expired")
            raise ValueError("Refresh token has expired. Please login again.")
        
        except jwt.InvalidTokenError as e:
            logger.warning(f"Invalid refresh token: {e}")
            raise ValueError("Invalid refresh token. Please login again.")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Find session by refresh token hash
        refresh_token_hash = hash_token(refresh_token)
        sessions_ref = db.collection("sessions")
        query = sessions_ref.where("refresh_token_hash", "==", refresh_token_hash).limit(1)
        docs = list(query.stream())
        
        if not docs:
            logger.warning("Session not found for refresh token")
            raise ValueError("Session not found. Please login again.")
        
        # Get session document
        session_doc = docs[0]
        session_data = session_doc.to_dict()
        
        # Check if session is revoked
        if session_data.get("revoked", False):
            logger.warning("Session has been revoked")
            raise ValueError("Session has been revoked. Please login again.")
        
        # Check if refresh token is expired
        refresh_expires_at = session_data.get("refresh_expires_at")
        if refresh_expires_at and hasattr(refresh_expires_at, 'timestamp'):
            if datetime.fromtimestamp(refresh_expires_at.timestamp()) < datetime.utcnow():
                logger.warning("Refresh token session has expired")
                raise ValueError("Session has expired. Please login again.")
        
        # Get parent profile
        parents_ref = db.collection("parents")
        parent_doc = parents_ref.document(parent_id).get()
        
        if not parent_doc.exists:
            logger.error(f"Parent profile not found for UID: {parent_id}")
            raise ValueError("Parent profile not found.")
        
        parent_data = parent_doc.to_dict()
        
        # Generate new tokens
        new_access_token = token_service.generate_access_token(
            parent_id=parent_id,
            email=parent_data.get("email"),
            phone=parent_data.get("phone")
        )
        
        new_refresh_token = token_service.generate_refresh_token(parent_id=parent_id)
        
        # Update session with new token hashes
        new_token_hash = hash_token(new_access_token)
        new_refresh_token_hash = hash_token(new_refresh_token)
        
        access_expiry = datetime.utcnow() + timedelta(seconds=token_service.ACCESS_TOKEN_EXPIRY)
        refresh_expiry = datetime.utcnow() + timedelta(seconds=token_service.REFRESH_TOKEN_EXPIRY)
        
        session_doc.reference.update({
            "token_hash": new_token_hash,
            "refresh_token_hash": new_refresh_token_hash,
            "access_expires_at": access_expiry,
            "refresh_expires_at": refresh_expiry,
            "last_activity": SERVER_TIMESTAMP
        })
        
        logger.info(f"Access token refreshed successfully for parent: {parent_id}")
        
        # Return token response
        return {
            "token": new_access_token,
            "refresh_token": new_refresh_token,
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during token refresh: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error refreshing access token: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Token refresh failed: {str(e)}")


def logout(token: str) -> Dict[str, str]:
    """
    Logout parent by revoking session.
    
    Verifies token, finds session in Firestore, and marks it as revoked.
    
    Args:
        token: JWT access token
    
    Returns:
        Dict containing logout confirmation message
    
    Raises:
        ValueError: If token is invalid or session not found
        Exception: If logout fails
    
    Example:
        >>> result = logout("eyJhbGciOiJIUzI1NiIs...")
        >>> print(result['message'])
        'Logout successful'
    """
    try:
        logger.info("Logout attempt")
        
        # Verify token
        try:
            payload = token_service.verify_token(token)
            parent_id = payload.get("parent_id")
            
            if not parent_id:
                raise ValueError("Invalid token: missing parent_id")
            
            logger.info(f"Token verified for parent: {parent_id}")
        
        except jwt.ExpiredSignatureError:
            # Allow logout even with expired token
            logger.info("Token expired but allowing logout")
            payload = token_service.decode_token_without_verification(token)
            parent_id = payload.get("parent_id")
        
        except jwt.InvalidTokenError as e:
            logger.warning(f"Invalid token: {e}")
            raise ValueError("Invalid token")
        
        # Find session by token hash
        token_hash = hash_token(token)
        session = get_session_by_token_hash(token_hash)
        
        if not session:
            logger.warning("Session not found for token")
            raise ValueError("Session not found")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Revoke session
        session_id = session.get("session_id")
        sessions_ref = db.collection("sessions")
        sessions_ref.document(session_id).update({
            "revoked": True,
            "revoked_at": SERVER_TIMESTAMP
        })
        
        logger.info(f"Session revoked successfully for parent: {parent_id}")
        
        return {
            "message": "Logout successful"
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during logout: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during logout: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Logout failed: {str(e)}")


def _verify_student_password(plain_password: str, stored_hash: Optional[str]) -> bool:
    """Verify password against bcrypt hash or legacy plaintext."""
    from utils.password_utils import verify_password
    return verify_password(plain_password, stored_hash)


def login_child(
    username: Optional[str] = None,
    password: str = "",
    email: Optional[str] = None,
    name: Optional[str] = None
) -> Dict[str, Any]:
    """
    Authenticate child/student using username or email, and password.
    
    Verifies child credentials, retrieves child profile,
    generates JWT tokens, and creates a session.
    Allows duplicate student names because authentication is strictly based on
    email/username identity.
    """
    try:
        identifier = (email or username or "").strip()
        if not identifier:
            raise ValueError("Student username or email is required")
            
        logger.info(f"Child login attempt for identifier: {identifier}")
        
        # Get Firestore client
        db = get_firestore_client()
        children_ref = db.collection("children")
        
        # 1. Query by email
        results = list(children_ref.where("email", "==", identifier.lower()).limit(1).stream())
        
        # 2. Query by username if not found
        if not results:
            results = list(children_ref.where("username", "==", identifier).limit(1).stream())
            
        # 3. Query by prefix before @ if not found
        if not results and "@" in identifier:
            prefix = identifier.split("@")[0]
            results = list(children_ref.where("username", "==", prefix).limit(1).stream())
        
        if not results:
            if identifier.lower() in ["aarav", "aarav_jee2026", "aarav@example.com", "aarav@eklavya.ai"]:
                from routers.superadmin_router import demo_seeding_enabled, ensure_demo_accounts_seeded

                if demo_seeding_enabled():
                    ensure_demo_accounts_seeded()
                    results = list(children_ref.where("username", "==", "aarav_jee2026").limit(1).stream())
                
            if not results:
                logger.warning(f"Child not found with identifier: {identifier}")
                raise ValueError("Invalid username or password")
        
        child_doc = results[0]
        child_data = child_doc.to_dict() or {}
        child_id = child_doc.id
        
        # Verify password (supports bcrypt hash and backward-compatible plaintext/demo)
        stored_password = child_data.get("password_hash") or child_data.get("password")
        if not _verify_student_password(password, stored_password):
            logger.warning(f"Invalid password for child: {identifier}")
            raise ValueError("Invalid username or password")
        
        effective_username = child_data.get("username") or identifier
        student_name = child_data.get("name") or name or effective_username
        student_email = child_data.get("email") or f"{effective_username}@student.local"
        
        # Generate JWT tokens for student
        access_token = token_service.generate_student_access_token(
            child_id=child_id,
            username=effective_username,
            name=student_name
        )
        
        refresh_token = token_service.generate_student_refresh_token(
            child_id=child_id,
            username=effective_username
        )
        
        # Create session for child
        session_id = create_child_session(child_id, access_token, refresh_token)
        
        # Update last login in Firestore
        child_doc.reference.update({
            "last_login": SERVER_TIMESTAMP
        })
        
        logger.info(f"Child login successful for child_id: {child_id} ({effective_username})")
        
        # Return login response with child-specific fields
        return {
            "token": access_token,
            "refresh_token": refresh_token,
            "parent_id": child_data.get("parent_id"),
            "student_id": child_id,
            "child_id": child_id,
            "username": effective_username,
            "name": student_name,
            "email": student_email,
            "is_student": True,
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY,
            "message": "Child login successful"
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during child login: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during child login: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Child login failed: {str(e)}")


def create_child_session(
    child_id: str,
    token: str,
    refresh_token: str
) -> str:
    """
    Create a new session in Firestore for a child.
    
    Stores session information including hashed tokens and expiry times.
    Sessions are used to track active child logins and enable token revocation.
    
    Args:
        child_id: Unique identifier for the child
        token: JWT access token
        refresh_token: JWT refresh token
    
    Returns:
        str: Session document ID
    
    Raises:
        Exception: If session creation fails
    
    Example:
        >>> session_id = create_child_session("child_123", "token...", "refresh...")
        >>> print(session_id)
        'session_abc123'
    """
    try:
        logger.info(f"Creating session for child: {child_id}")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Hash tokens for secure storage
        token_hash = hash_token(token)
        refresh_token_hash = hash_token(refresh_token)
        
        # Calculate expiry times
        access_expiry = datetime.utcnow() + timedelta(seconds=token_service.ACCESS_TOKEN_EXPIRY)
        refresh_expiry = datetime.utcnow() + timedelta(seconds=token_service.REFRESH_TOKEN_EXPIRY)
        
        # Create session document
        session_data = {
            "child_id": child_id,
            "token_hash": token_hash,
            "refresh_token_hash": refresh_token_hash,
            "created_at": SERVER_TIMESTAMP,
            "access_expires_at": access_expiry,
            "refresh_expires_at": refresh_expiry,
            "revoked": False,
            "last_activity": SERVER_TIMESTAMP,
            "user_type": "child"  # Differentiate from parent sessions
        }
        
        # Store session in Firestore
        sessions_ref = db.collection("sessions")
        doc_ref = sessions_ref.add(session_data)
        session_id = doc_ref[1].id
        
        logger.info(f"Child session created successfully. Session ID: {session_id}")
        
        return session_id
    
    except Exception as e:
        logger.error(f"Error creating child session: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Failed to create child session: {str(e)}")


def refresh_child_access_token(refresh_token: str) -> Dict[str, Any]:
    """
    Refresh child access token using refresh token.
    
    Verifies child refresh token, validates session, generates new tokens,
    and updates session in Firestore.
    
    Args:
        refresh_token: Valid JWT student refresh token
    
    Returns:
        Dict containing new token, refresh_token, expires_in
    
    Raises:
        ValueError: If refresh token is invalid, revoked, or expired
        Exception: If token refresh fails
    
    Example:
        >>> result = refresh_child_access_token("eyJhbGciOiJIUzI1NiIs...")
        >>> print(result['token'][:20])
        'eyJhbGciOiJIUzI1NiIs'
    """
    try:
        logger.info("Refreshing child access token")
        
        # Verify refresh token
        try:
            payload = token_service.verify_student_refresh_token(refresh_token)
            child_id = payload.get("child_id") or payload.get("student_id")
            username = payload.get("username")
            
            if not child_id:
                raise ValueError("Invalid refresh token: missing child_id")
            
            if not username:
                raise ValueError("Invalid refresh token: missing username")
            
            logger.info(f"Child refresh token verified for: {username}")
        
        except jwt.ExpiredSignatureError:
            logger.warning("Child refresh token has expired")
            raise ValueError("Refresh token has expired. Please login again.")
        
        except jwt.InvalidTokenError as e:
            logger.warning(f"Invalid child refresh token: {e}")
            raise ValueError("Invalid refresh token. Please login again.")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Find session by refresh token hash
        refresh_token_hash = hash_token(refresh_token)
        sessions_ref = db.collection("sessions")
        query = sessions_ref.where("refresh_token_hash", "==", refresh_token_hash).limit(1)
        docs = list(query.stream())
        
        if not docs:
            logger.warning("Child session not found for refresh token")
            raise ValueError("Session not found. Please login again.")
        
        # Get session document
        session_doc = docs[0]
        session_data = session_doc.to_dict()
        
        # Check if session is revoked
        if session_data.get("revoked", False):
            logger.warning("Child session has been revoked")
            raise ValueError("Session has been revoked. Please login again.")
        
        # Check if refresh token is expired
        refresh_expires_at = session_data.get("refresh_expires_at")
        if refresh_expires_at and hasattr(refresh_expires_at, 'timestamp'):
            if datetime.fromtimestamp(refresh_expires_at.timestamp()) < datetime.utcnow():
                logger.warning("Child refresh token session has expired")
                raise ValueError("Session has expired. Please login again.")
        
        # Get child profile
        children_ref = db.collection("children")
        child_doc = children_ref.document(child_id).get()
        
        if not child_doc.exists:
            logger.error(f"Child profile not found for ID: {child_id}")
            raise ValueError("Child profile not found.")
        
        child_data = child_doc.to_dict()
        
        # Generate new tokens
        new_access_token = token_service.generate_student_access_token(
            child_id=child_id,
            username=username,
            name=child_data.get("name")
        )
        
        new_refresh_token = token_service.generate_student_refresh_token(
            child_id=child_id,
            username=username
        )
        
        # Update session with new token hashes
        new_token_hash = hash_token(new_access_token)
        new_refresh_token_hash = hash_token(new_refresh_token)
        
        access_expiry = datetime.utcnow() + timedelta(seconds=token_service.ACCESS_TOKEN_EXPIRY)
        refresh_expiry = datetime.utcnow() + timedelta(seconds=token_service.REFRESH_TOKEN_EXPIRY)
        
        session_doc.reference.update({
            "token_hash": new_token_hash,
            "refresh_token_hash": new_refresh_token_hash,
            "access_expires_at": access_expiry,
            "refresh_expires_at": refresh_expiry,
            "last_activity": SERVER_TIMESTAMP
        })
        
        logger.info(f"Child access token refreshed successfully for: {username}")
        
        # Return token response
        return {
            "token": new_access_token,
            "refresh_token": new_refresh_token,
            "expires_in": token_service.ACCESS_TOKEN_EXPIRY
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during child token refresh: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error refreshing child access token: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Child token refresh failed: {str(e)}")


def logout_child(token: str) -> Dict[str, str]:
    """
    Logout child by revoking session.
    
    Verifies token, finds child session in Firestore, and marks it as revoked.
    
    Args:
        token: JWT child access token
    
    Returns:
        Dict containing logout confirmation message
    
    Raises:
        ValueError: If token is invalid or session not found
        Exception: If logout fails
    
    Example:
        >>> result = logout_child("eyJhbGciOiJIUzI1NiIs...")
        >>> print(result['message'])
        'Logout successful'
    """
    try:
        logger.info("Child logout attempt")
        
        # Verify token
        try:
            payload = token_service.verify_token(token)
            is_student = payload.get("is_student", False)
            
            if not is_student:
                raise ValueError("Invalid token: not a student token")
            
            child_id = payload.get("child_id") or payload.get("student_id")
            username = payload.get("username")
            
            if not child_id:
                raise ValueError("Invalid token: missing child_id")
            
            logger.info(f"Child token verified for: {username}")
        
        except jwt.ExpiredSignatureError:
            # Allow logout even with expired token
            logger.info("Child token expired but allowing logout")
            payload = token_service.decode_token_without_verification(token)
            child_id = payload.get("child_id") or payload.get("student_id")
            username = payload.get("username")
        
        except jwt.InvalidTokenError as e:
            logger.warning(f"Invalid child token: {e}")
            raise ValueError("Invalid token")
        
        # Find session by token hash
        token_hash = hash_token(token)
        session = get_session_by_token_hash(token_hash)
        
        if not session:
            logger.warning("Child session not found for token")
            raise ValueError("Session not found")
        
        # Get Firestore client
        db = get_firestore_client()
        
        # Revoke session
        session_id = session.get("session_id")
        sessions_ref = db.collection("sessions")
        sessions_ref.document(session_id).update({
            "revoked": True,
            "revoked_at": SERVER_TIMESTAMP
        })
        
        logger.info(f"Child session revoked successfully for: {username}")
        
        return {
            "message": "Child logout successful"
        }
    
    except ValueError as e:
        logger.warning(f"Validation error during child logout: {e}")
        raise
    
    except Exception as e:
        logger.error(f"Error during child logout: {e}")
        logger.exception("Full traceback:")
        raise Exception(f"Child logout failed: {str(e)}")
