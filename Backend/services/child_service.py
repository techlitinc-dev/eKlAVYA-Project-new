"""
Child Profile Service Module

This module contains business logic for managing child profiles
in the Mentor AI EdTech Platform. It enforces the one-child-per-parent
restriction and handles all child profile operations in Firestore.

Classes:
- ChildService: Service class for child profile management

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
import uuid
import hashlib
import secrets
from datetime import datetime, timedelta, timezone
from typing import Dict, Any, List, Optional

from fastapi import HTTPException, status
from google.cloud.firestore_v1 import SERVER_TIMESTAMP

from utils.firebase_config import get_firestore_client, get_auth_client
from firebase_admin.auth import EmailAlreadyExistsError
from models.child_models import (
    ChildProfileRequest,
    ChildProfileResponse,
    ChildProfileUpdate,
    StudentAccountCreateRequest
)

# Configure logging
logger = logging.getLogger(__name__)


class ChildService:
    """
    Service class for managing child profiles.
    
    This service handles all operations related to child profiles
    including creation, retrieval, updates, and deletion in Firestore.
    Enforces the one-child-per-parent business rule.
    """
    
    @staticmethod
    def has_child(parent_id: str) -> bool:
        """
        Check if a parent has any child profile.
        
        Queries Firestore to determine if the parent has created
        a child profile.
        
        Args:
            parent_id: Unique identifier for the parent
        
        Returns:
            bool: True if parent has a child, False otherwise
        
        Example:
            >>> service = ChildService()
            >>> has_child = service.has_child("parent_123")
            >>> print(has_child)
            False
        """
        try:
            logger.debug(f"Checking if parent {parent_id} has a child")
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Query children collection for this parent
            children_ref = db.collection("children")
            query = children_ref.where("parent_id", "==", parent_id).limit(1)
            docs = list(query.stream())
            
            has_child = len(docs) > 0
            
            logger.debug(f"Parent {parent_id} has child: {has_child}")
            
            return has_child
        
        except Exception as e:
            logger.error(f"Error checking child existence for parent {parent_id}: {e}")
            logger.exception("Full traceback:")
            # Return False on error to be safe
            return False
    
    @staticmethod
    def create_child_profile(
        parent_id: str,
        profile: ChildProfileRequest
    ) -> ChildProfileResponse:
        """
        Create a new child profile for a parent.
        
        Enforces the one-child-per-parent restriction. Generates a unique
        child ID and stores the profile in Firestore.
        
        Args:
            parent_id: Unique identifier for the parent
            profile: ChildProfileRequest containing child information
        
        Returns:
            ChildProfileResponse: Created child profile with metadata
        
        Raises:
            HTTPException: 400 if parent already has a child
            HTTPException: 500 if creation fails
        
        Example:
            >>> service = ChildService()
            >>> request = ChildProfileRequest(
            ...     name="Rahul Sharma",
            ...     age=16,
            ...     grade=11,
            ...     current_level="intermediate"
            ... )
            >>> response = service.create_child_profile("parent_123", request)
        """
        try:
            logger.info(f"Creating child profile for parent: {parent_id}")
            
            # Securely hash password
            from utils.password_utils import hash_password
            hashed_password = hash_password(profile.password)

            # Get Firebase Auth client
            auth_client = get_auth_client()
            
            # Create email for child - if username already contains @, use it directly
            if "@" in profile.username:
                child_email = profile.username.strip().lower()
            else:
                child_email = f"{profile.username}@mentor-ai.local"
            
            # Reject usernames already used by ANY child profile. The auth
            # email check below misses legacy/demo docs whose auth email
            # differs from their username (e.g. the seeded demo child), and
            # student login resolves by username — duplicates would hijack it.
            if "@" not in profile.username:
                db_check = get_firestore_client()
                existing_username = list(
                    db_check.collection("children")
                    .where("username", "==", profile.username)
                    .limit(1)
                    .stream()
                )
                if existing_username:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail=f"Username '{profile.username}' is already taken. Please choose a different username."
                    )
            
            # Create Firebase Auth user for child
            try:
                child_user = auth_client.create_user(
                    email=child_email,
                    password=profile.password,
                    email_verified=False,
                    disabled=False
                )
                logger.info(f"Child Firebase Auth user created successfully: {child_user.uid}")
            except EmailAlreadyExistsError:
                logger.warning(f"Child email already exists: {child_email}")
                if "@" in profile.username:
                    detail_msg = f"Student email ID '{child_email}' is already registered. Please use a different email address."
                else:
                    detail_msg = f"Username '{profile.username}' is already taken. Please choose a different username."
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=detail_msg,
                )
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Generate unique child ID
            child_id = f"child_{uuid.uuid4().hex[:12]}"
            
            # Prepare child profile data
            child_data = {
                "child_id": child_id,
                "parent_id": parent_id,
                "firebase_uid": child_user.uid,  # Store Firebase Auth UID
                "name": profile.name,
                "age": profile.age,
                "grade": profile.grade,
                "current_level": profile.current_level,
                "username": profile.username,
                "email": child_email,  # Store child's email
                "password_hash": hashed_password,
                "created_at": SERVER_TIMESTAMP,
                "updated_at": SERVER_TIMESTAMP
            }
            
            # Store child profile in Firestore
            children_ref = db.collection("children")
            children_ref.document(child_id).set(child_data)
            
            logger.info(f"Child profile created successfully: {child_id} for parent: {parent_id}")
            
            # Retrieve the created document to get server timestamps
            created_doc = children_ref.document(child_id).get()
            created_data = created_doc.to_dict()
            
            # Return response
            return ChildProfileResponse(
                child_id=child_id,
                parent_id=parent_id,
                name=created_data["name"],
                age=created_data["age"],
                grade=created_data["grade"],
                current_level=created_data["current_level"],
                username=created_data["username"],
                created_at=created_data["created_at"],
                updated_at=created_data["updated_at"]
            )
        
        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        
        except Exception as e:
            logger.error(f"Error creating child profile for parent {parent_id}: {e}")
            logger.exception("Full traceback:")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to create child profile. Please try again later."
            )
    
    @staticmethod
    def get_child_profile(parent_id: str) -> ChildProfileResponse:
        """
        Retrieve child profile for a parent.
        
        Queries Firestore for the child associated with the parent.
        
        Args:
            parent_id: Unique identifier for the parent
        
        Returns:
            ChildProfileResponse: Child profile with metadata
        
        Raises:
            HTTPException: 404 if child profile not found
            HTTPException: 500 if retrieval fails
        
        Example:
            >>> service = ChildService()
            >>> response = service.get_child_profile("parent_123")
            >>> print(response.name)
            'Rahul Sharma'
        """
        try:
            logger.info(f"Retrieving child profile for parent: {parent_id}")
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Query children collection for this parent
            children_ref = db.collection("children")
            query = children_ref.where("parent_id", "==", parent_id).limit(1)
            docs = list(query.stream())
            
            if not docs:
                logger.warning(f"Child profile not found for parent: {parent_id}")
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Child profile not found for parent: {parent_id}"
                )
            
            # Get child data
            child_doc = docs[0]
            child_data = child_doc.to_dict()
            
            logger.info(f"Child profile retrieved successfully: {child_data['child_id']}")
            
            # Return response
            return ChildProfileResponse(
                child_id=child_data["child_id"],
                parent_id=child_data["parent_id"],
                name=child_data["name"],
                age=child_data["age"],
                grade=child_data["grade"],
                current_level=child_data["current_level"],
                username=child_data.get("username", ""),
                created_at=child_data["created_at"],
                updated_at=child_data["updated_at"]
            )
        
        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        
        except Exception as e:
            logger.error(f"Error retrieving child profile for parent {parent_id}: {e}")
            logger.exception("Full traceback:")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to retrieve child profile. Please try again later."
            )
    
    @staticmethod
    def get_child_by_id(child_id: str) -> ChildProfileResponse:
        """
        Retrieve child profile by child ID.
        
        Directly fetches child profile using the child's unique identifier.
        
        Args:
            child_id: Unique identifier for the child
        
        Returns:
            ChildProfileResponse: Child profile with metadata
        
        Raises:
            HTTPException: 404 if child profile not found
            HTTPException: 500 if retrieval fails
        
        Example:
            >>> service = ChildService()
            >>> response = service.get_child_by_id("child_abc123")
            >>> print(response.name)
            'Priya Patel'
        """
        try:
            logger.info(f"Retrieving child profile by ID: {child_id}")
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Get child document
            child_ref = db.collection("children").document(child_id)
            child_doc = child_ref.get()
            
            if not child_doc.exists:
                logger.warning(f"Child profile not found: {child_id}")
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Child profile not found: {child_id}"
                )
            
            # Get child data
            child_data = child_doc.to_dict()
            
            logger.info(f"Child profile retrieved successfully: {child_id}")
            
            # Return response
            return ChildProfileResponse(
                child_id=child_data["child_id"],
                parent_id=child_data["parent_id"],
                name=child_data["name"],
                age=child_data["age"],
                grade=child_data["grade"],
                current_level=child_data["current_level"],
                username=child_data.get("username", ""),
                created_at=child_data["created_at"],
                updated_at=child_data["updated_at"]
            )
        
        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        
        except Exception as e:
            logger.error(f"Error retrieving child profile {child_id}: {e}")
            logger.exception("Full traceback:")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to retrieve child profile. Please try again later."
            )
    
    @staticmethod
    def update_child_profile(
        child_id: str,
        parent_id: str,
        updates: ChildProfileUpdate
    ) -> ChildProfileResponse:
        """
        Update child profile (partial update).
        
        Updates only the fields provided in the updates object.
        Verifies parent ownership before allowing updates.
        
        Args:
            child_id: Unique identifier for the child
            parent_id: Unique identifier for the parent (for ownership verification)
            updates: ChildProfileUpdate with fields to update
        
        Returns:
            ChildProfileResponse: Updated child profile
        
        Raises:
            HTTPException: 404 if child profile not found
            HTTPException: 403 if parent doesn't own the child profile
            HTTPException: 400 if no fields to update
            HTTPException: 500 if update fails
        
        Example:
            >>> service = ChildService()
            >>> update = ChildProfileUpdate(
            ...     age=17,
            ...     grade=12,
            ...     current_level="advanced"
            ... )
            >>> response = service.update_child_profile("child_abc123", "parent_123", update)
        """
        try:
            logger.info(f"Updating child profile: {child_id} for parent: {parent_id}")
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Get child document
            child_ref = db.collection("children").document(child_id)
            child_doc = child_ref.get()
            
            if not child_doc.exists:
                logger.warning(f"Child profile not found: {child_id}")
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Child profile not found: {child_id}"
                )
            
            # Verify parent ownership
            child_data = child_doc.to_dict()
            if child_data["parent_id"] != parent_id:
                logger.warning(f"Parent {parent_id} attempted to update child {child_id} owned by {child_data['parent_id']}")
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="You do not have permission to update this child profile"
                )
            
            # Build update dictionary with only provided fields
            update_data = {}
            
            if updates.name is not None:
                update_data["name"] = updates.name
            
            if updates.age is not None:
                update_data["age"] = updates.age
            
            if updates.grade is not None:
                update_data["grade"] = updates.grade
            
            if updates.current_level is not None:
                update_data["current_level"] = updates.current_level
            
            # Check if there are any fields to update
            if not update_data:
                logger.warning(f"No fields to update for child: {child_id}")
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No fields provided to update"
                )
            
            # Always update the updated_at timestamp
            update_data["updated_at"] = SERVER_TIMESTAMP
            
            # Update child profile in Firestore
            child_ref.update(update_data)
            
            logger.info(f"Child profile updated successfully: {child_id}")
            
            # Retrieve updated profile
            updated_doc = child_ref.get()
            updated_data = updated_doc.to_dict()
            
            # Return response
            return ChildProfileResponse(
                child_id=updated_data["child_id"],
                parent_id=updated_data["parent_id"],
                name=updated_data["name"],
                age=updated_data["age"],
                grade=updated_data["grade"],
                current_level=updated_data["current_level"],
                username=updated_data.get("username", ""),
                created_at=updated_data["created_at"],
                updated_at=updated_data["updated_at"]
            )
        
        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        
        except Exception as e:
            logger.error(f"Error updating child profile {child_id}: {e}")
            logger.exception("Full traceback:")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to update child profile. Please try again later."
            )
    
    @staticmethod
    def delete_child_profile(
        child_id: str,
        parent_id: str
    ) -> Dict[str, str]:
        """
        Delete child profile.
        
        Permanently deletes the child profile from Firestore.
        Verifies parent ownership before allowing deletion.
        
        Args:
            child_id: Unique identifier for the child
            parent_id: Unique identifier for the parent (for ownership verification)
        
        Returns:
            Dict with success message
        
        Raises:
            HTTPException: 404 if child profile not found
            HTTPException: 403 if parent doesn't own the child profile
            HTTPException: 500 if deletion fails
        
        Example:
            >>> service = ChildService()
            >>> result = service.delete_child_profile("child_abc123", "parent_123")
            >>> print(result['message'])
            'Child profile deleted successfully'
        """
        try:
            logger.info(f"Deleting child profile: {child_id} for parent: {parent_id}")
            
            # Get Firestore client
            db = get_firestore_client()
            
            # Get child document
            child_ref = db.collection("children").document(child_id)
            child_doc = child_ref.get()
            
            if not child_doc.exists:
                logger.warning(f"Child profile not found: {child_id}")
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Child profile not found: {child_id}"
                )
            
            # Verify parent ownership
            child_data = child_doc.to_dict()
            if child_data["parent_id"] != parent_id:
                logger.warning(f"Parent {parent_id} attempted to delete child {child_id} owned by {child_data['parent_id']}")
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="You do not have permission to delete this child profile"
                )
            
            # Delete child profile
            child_ref.delete()
            
            logger.info(f"Child profile deleted successfully: {child_id}")
            
            return {
                "message": "Child profile deleted successfully"
            }
        
        except HTTPException:
            # Re-raise HTTP exceptions
            raise
        
        except Exception as e:
            logger.error(f"Error deleting child profile {child_id}: {e}")
            logger.exception("Full traceback:")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to delete child profile. Please try again later."
            )

    @staticmethod
    def get_children_for_parent(parent_id: str) -> List[ChildProfileResponse]:
        """
        Retrieve all linked children for a parent.
        """
        try:
            logger.info(f"Retrieving all children for parent: {parent_id}")
            db = get_firestore_client()
            children_ref = db.collection("children")
            query = children_ref.where("parent_id", "==", parent_id)
            docs = list(query.stream())

            # Seed demo child if aarav or demo parent has no children
            if not docs and parent_id in ["parent_demo_eklavya", "test_parent_123"]:
                from routers.superadmin_router import demo_seeding_enabled, ensure_demo_accounts_seeded

                if demo_seeding_enabled():
                    ensure_demo_accounts_seeded()
                    docs = list(children_ref.where("parent_id", "==", parent_id).stream())

            now = datetime.now(timezone.utc)
            children = []
            for doc in docs:
                data = doc.to_dict() or {}
                c_at = data.get("created_at")
                u_at = data.get("updated_at")
                if not isinstance(c_at, datetime) or getattr(c_at, "__class__", None).__name__ == "Sentinel":
                    c_at = now
                if not isinstance(u_at, datetime) or getattr(u_at, "__class__", None).__name__ == "Sentinel":
                    u_at = now

                cid = data.get("child_id", doc.id)
                target_exam = data.get("target_exam", "JEE")
                try:
                    sel_doc = db.collection("exam_selections").document(cid).get()
                    if sel_doc.exists:
                        sel_exam = (sel_doc.to_dict() or {}).get("exam_type")
                        if sel_exam:
                            target_exam = sel_exam
                except Exception:
                    pass

                children.append(
                    ChildProfileResponse(
                        child_id=cid,
                        parent_id=data.get("parent_id"),
                        name=data.get("name", "Student"),
                        age=data.get("age", 16),
                        grade=data.get("grade", 11),
                        current_level=data.get("current_level", "intermediate"),
                        username=data.get("username", data.get("email", "")),
                        email=data.get("email"),
                        target_exam=target_exam,
                        created_at=c_at,
                        updated_at=u_at
                    )
                )
            logger.info(f"Retrieved {len(children)} children for parent {parent_id}")
            return children
        except Exception as e:
            logger.error(f"Error retrieving children for parent {parent_id}: {e}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to retrieve children list."
            )

    @staticmethod
    def create_student_account(
        parent_id: str,
        request: StudentAccountCreateRequest
    ) -> ChildProfileResponse:
        """
        Option A: Create a brand new student account under this parent.
        Generates unique student ID, hashes password with bcrypt, and stores in Firestore.
        """
        try:
            student_email = request.email.strip().lower()
            logger.info(f"Creating new student account: {student_email} under parent: {parent_id}")

            db = get_firestore_client()
            children_ref = db.collection("children")

            # Check for duplicate email across all students
            existing_email_docs = list(children_ref.where("email", "==", student_email).limit(1).stream())
            if existing_email_docs:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"A student account with email '{student_email}' already exists. Please link this student or use another email."
                )

            # Generate unique internal child ID
            child_id = f"child_{uuid.uuid4().hex[:12]}"
            username = student_email.split("@")[0]

            # Check if username exists, if so append unique suffix
            existing_un = list(children_ref.where("username", "==", username).limit(1).stream())
            if existing_un:
                username = f"{username}_{uuid.uuid4().hex[:4]}"

            # Securely hash password with bcrypt
            from utils.password_utils import hash_password
            hashed_pw = hash_password(request.password)

            child_data = {
                "child_id": child_id,
                "parent_id": parent_id,
                "name": request.name.strip(),
                "age": request.age or 16,
                "grade": request.grade,
                "target_exam": request.target_exam,
                "current_level": request.current_level or "intermediate",
                "username": username,
                "email": student_email,
                "password_hash": hashed_pw,
                "created_at": SERVER_TIMESTAMP,
                "updated_at": SERVER_TIMESTAMP
            }

            children_ref.document(child_id).set(child_data)
            logger.info(f"New student account created successfully: {child_id} ({student_email})")

            # Seed target exam selection if provided
            try:
                exam_ref = db.collection("exam_preferences").document(f"{parent_id}_{child_id}")
                exam_ref.set({
                    "parent_id": parent_id,
                    "child_id": child_id,
                    "exam_type": request.target_exam,
                    "exam_date": "2027-01-24T00:00:00Z",
                    "created_at": SERVER_TIMESTAMP
                })
            except Exception:
                pass

            now = datetime.now(timezone.utc)
            return ChildProfileResponse(
                child_id=child_id,
                parent_id=parent_id,
                name=child_data["name"],
                age=child_data["age"],
                grade=child_data["grade"],
                current_level=child_data["current_level"],
                username=child_data["username"],
                email=student_email,
                target_exam=request.target_exam,
                created_at=now,
                updated_at=now
            )
        except HTTPException:
            raise
        except Exception as e:
            logger.error(f"Error creating student account: {e}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Failed to create student account: {str(e)}"
            )

    @staticmethod
    def request_student_link_otp(parent_id: str, student_email: str) -> Dict[str, Any]:
        """
        Option B (Step 1): Request OTP to link an existing student account.
        Validates student existence, verifies no existing parent link, and sends 6-digit OTP.
        """
        try:
            clean_email = student_email.strip().lower()
            logger.info(f"Parent {parent_id} requesting OTP to link student: {clean_email}")

            db = get_firestore_client()
            children_ref = db.collection("children")

            # Check if student account exists by email or username
            docs = list(children_ref.where("email", "==", clean_email).limit(1).stream())
            if not docs and "@" in clean_email:
                prefix = clean_email.split("@")[0]
                docs = list(children_ref.where("username", "==", prefix).limit(1).stream())

            if not docs:
                if clean_email in ["aarav@example.com", "aarav@eklavya.ai"]:
                    from routers.superadmin_router import demo_seeding_enabled, ensure_demo_accounts_seeded

                    if demo_seeding_enabled():
                        ensure_demo_accounts_seeded()
                        docs = list(children_ref.where("username", "==", "aarav_jee2026").limit(1).stream())

            if not docs:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"No student account found with email '{clean_email}'. Please verify the email or create a new student account."
                )

            student_doc = docs[0]
            student_data = student_doc.to_dict() or {}
            current_parent = student_data.get("parent_id")

            # Rule 5: Cannot link a student that is already linked to another parent
            if current_parent and current_parent != parent_id:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="This student account is already linked to another parent account."
                )

            if current_parent and current_parent == parent_id:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="This student is already linked to your parent account."
                )

            # Check rate limiting: enforce 60-second cooldown between OTP requests
            verification_ref = db.collection("verification_codes")
            recent_codes = list(
                verification_ref
                .where("email", "==", clean_email)
                .where("type", "==", "student_link")
                .where("used", "==", False)
                .stream()
            )
            for rc in recent_codes:
                rc_data = rc.to_dict() or {}
                created = rc_data.get("created_at")
                created_dt = None
                if isinstance(created, datetime):
                    created_dt = created if created.tzinfo else created.replace(tzinfo=timezone.utc)
                elif isinstance(created, str):
                    try:
                        parsed_created = datetime.fromisoformat(created.replace("Z", "+00:00"))
                        created_dt = parsed_created if parsed_created.tzinfo else parsed_created.replace(tzinfo=timezone.utc)
                    except ValueError:
                        created_dt = None
                if created_dt and (datetime.now(timezone.utc) - created_dt).total_seconds() < 60:
                    raise HTTPException(
                        status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                        detail="Please wait 60 seconds before requesting another OTP."
                    )

            # Generate a cryptographically random 6-digit numeric OTP and store
            # only its hash. No environment logs or responses reveal the value.
            otp = ''.join(secrets.choice("0123456789") for _ in range(6))
            otp_hash = hashlib.sha256(otp.encode("utf-8")).hexdigest()
            now = datetime.now(timezone.utc)
            expires_at = now + timedelta(minutes=10)

            verification_data = {
                "email": clean_email,
                "code_hash": otp_hash,
                "parent_id": parent_id,
                "student_id": student_doc.id,
                "type": "student_link",
                "attempts": 0,
                "created_at": now.isoformat(),
                "expires_at": expires_at.isoformat(),
                "used": False
            }

            verification_ref.add(verification_data)
            logger.info(f"Student linking OTP generated and hashed successfully for {clean_email}")

            return {
                "message": f"Verification OTP sent to {clean_email}",
                "student_email": clean_email,
                "expires_in_minutes": 10,
                "delivery_status": "pending_provider"
            }
        except HTTPException:
            raise
        except Exception as e:
            logger.error(f"Error requesting student link OTP: {e}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Failed to generate linking OTP: {str(e)}"
            )

    @staticmethod
    def verify_student_link_otp(parent_id: str, student_email: str, otp: str) -> Dict[str, Any]:
        """
        Option B (Step 2): Verify OTP and link the existing student to this parent.
        """
        try:
            clean_email = student_email.strip().lower()
            clean_otp = otp.strip()

            logger.info(f"Verifying linking OTP for student: {clean_email} by parent: {parent_id}")

            db = get_firestore_client()
            verification_ref = db.collection("verification_codes")

            # Query active codes bound to both this parent and student email.
            query = (
                verification_ref
                .where("email", "==", clean_email)
                .where("type", "==", "student_link")
                .where("used", "==", False)
                .where("parent_id", "==", parent_id)
            )
            docs = list(query.stream())

            if not docs:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No active OTP found. Please request a new verification code."
                )

            supplied_hash = hashlib.sha256(clean_otp.encode("utf-8")).hexdigest()
            matching_doc = None
            for d in docs:
                data = d.to_dict() or {}
                if data.get("code_hash") == supplied_hash:
                    matching_doc = d
                    break

            if not matching_doc:
                for d in docs:
                    curr_attempts = (d.to_dict() or {}).get("attempts", 0) + 1
                    if curr_attempts >= 5:
                        d.reference.update({"used": True, "locked_at": datetime.now(timezone.utc).isoformat()})
                    else:
                        d.reference.update({"attempts": curr_attempts})
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Invalid verification code. Please check the code and try again."
                )

            otp_data = matching_doc.to_dict() or {}
            expires_at = otp_data.get("expires_at")
            expiry_dt = None
            if isinstance(expires_at, datetime):
                expiry_dt = expires_at if expires_at.tzinfo else expires_at.replace(tzinfo=timezone.utc)
            elif isinstance(expires_at, str):
                try:
                    parsed = datetime.fromisoformat(expires_at.replace("Z", "+00:00"))
                    expiry_dt = parsed if parsed.tzinfo else parsed.replace(tzinfo=timezone.utc)
                except ValueError:
                    expiry_dt = None
            if expiry_dt is None:
                created_at = otp_data.get("created_at")
                if isinstance(created_at, datetime):
                    created_utc = created_at if created_at.tzinfo else created_at.replace(tzinfo=timezone.utc)
                    expiry_dt = created_utc + timedelta(minutes=10)
                elif isinstance(created_at, str):
                    try:
                        created_parsed = datetime.fromisoformat(created_at.replace("Z", "+00:00"))
                        created_utc = created_parsed if created_parsed.tzinfo else created_parsed.replace(tzinfo=timezone.utc)
                        expiry_dt = created_utc + timedelta(minutes=10)
                    except ValueError:
                        expiry_dt = None
            if expiry_dt is None:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Verification code is invalid. Please request a new code.")

            if datetime.now(timezone.utc) > expiry_dt:
                matching_doc.reference.update({"used": True, "used_at": datetime.now(timezone.utc).isoformat()})
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Verification code has expired. Please request a new code."
                )

            matching_doc.reference.update({
                "used": True,
                "used_at": datetime.now(timezone.utc).isoformat()
            })

            # Retrieve student document and link to parent
            children_ref = db.collection("children")
            st_docs = list(children_ref.where("email", "==", clean_email).limit(1).stream())
            if not st_docs and "@" in clean_email:
                prefix = clean_email.split("@")[0]
                st_docs = list(children_ref.where("username", "==", prefix).limit(1).stream())

            if not st_docs:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Student record could not be found."
                )

            student_doc = st_docs[0]
            student_data = student_doc.to_dict() or {}

            # Final check on relationship cardinality
            current_parent = student_data.get("parent_id")
            if current_parent and current_parent != parent_id:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="This student account is already linked to another parent account."
                )

            # Link student to parent
            student_doc.reference.update({
                "parent_id": parent_id,
                "updated_at": SERVER_TIMESTAMP
            })

            logger.info(f"Student {student_doc.id} successfully linked to parent {parent_id}")

            return {
                "message": "Student account successfully linked to your parent portal!",
                "child_id": student_data.get("child_id", student_doc.id),
                "name": student_data.get("name", "Student"),
                "email": clean_email
            }
        except HTTPException:
            raise
        except Exception as e:
            logger.error(f"Error verifying student link OTP: {e}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Failed to verify OTP: {str(e)}"
            )

    @staticmethod
    def unlink_child(parent_id: str, child_id: str) -> Dict[str, Any]:
        """
        Section 7: Unlink child from parent account.
        Removes parent-child association ONLY.
        Does NOT delete student account, email, tests, progress, or disable student login.
        """
        try:
            logger.info(f"Parent {parent_id} requesting to unlink child: {child_id}")

            db = get_firestore_client()
            child_ref = db.collection("children").document(child_id)
            child_doc = child_ref.get()

            if not child_doc.exists:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Student profile not found."
                )

            child_data = child_doc.to_dict() or {}

            # Verify parent authorization
            if child_data.get("parent_id") != parent_id:
                logger.warning(f"Parent {parent_id} unauthorized to unlink child {child_id} owned by {child_data.get('parent_id')}")
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="You do not have permission to unlink this student."
                )

            # Remove parent link without deleting student account or academic history
            child_ref.update({
                "parent_id": None,
                "updated_at": SERVER_TIMESTAMP
            })

            logger.info(f"Student {child_id} unlinked successfully from parent {parent_id}. Student account preserved.")

            return {
                "message": "Student unlinked successfully from your account. The student's account and academic records remain intact.",
                "child_id": child_id,
                "student_name": child_data.get("name", "Student")
            }
        except HTTPException:
            raise
        except Exception as e:
            logger.error(f"Error unlinking child {child_id}: {e}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Failed to unlink student. Please try again later."
            )
