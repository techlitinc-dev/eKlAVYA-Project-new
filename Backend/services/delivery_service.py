"""
Delivery provider adapters for verification and recovery codes (GAP-023).

Email and SMS delivery are activated only when the corresponding environment
configuration is present:

- Email: ``SMTP_HOST``, ``SMTP_PORT`` (default 465), ``SMTP_USER``,
  ``SMTP_PASSWORD``, ``SMTP_FROM``.
- SMS: ``TWILIO_ACCOUNT_SID``, ``TWILIO_AUTH_TOKEN``, ``TWILIO_FROM_NUMBER``.

When unconfigured, ``*_delivery_configured()`` returns False and callers must
fail honestly (production: error, no usable undelivered code; development: the
existing dev-only in-response code convenience applies). Credentials are read
from the environment only and are never logged.
"""

import logging
import os
import smtplib
from email.message import EmailMessage
from typing import Optional, Protocol, Tuple

logger = logging.getLogger(__name__)


class DeliveryError(RuntimeError):
    """Raised when a provider is configured but delivery fails."""


class EmailDeliveryProvider(Protocol):
    def send(self, to: str, subject: str, body: str) -> str: ...


class SmtpEmailProvider:
    """SMTP-backed email delivery (``smtplib``, SSL)."""

    def __init__(
        self,
        host: str,
        port: int,
        username: str,
        password: str,
        from_address: str,
    ):
        self._host = host
        self._port = port
        self._username = username
        self._password = password
        self._from = from_address

    def send(self, to: str, subject: str, body: str) -> str:
        message = EmailMessage()
        message["From"] = self._from
        message["To"] = to
        message["Subject"] = subject
        message.set_content(body)
        try:
            with smtplib.SMTP_SSL(self._host, self._port, timeout=30) as server:
                server.login(self._username, self._password)
                server.send_message(message)
        except Exception as exc:
            # Never include credentials or server internals beyond the host.
            logger.error(f"SMTP delivery to {to} via {self._host} failed: {type(exc).__name__}")
            raise DeliveryError(f"Email delivery failed: {type(exc).__name__}") from exc
        return f"smtp:{self._host}"


class SmsDeliveryProvider(Protocol):
    def send(self, to: str, body: str) -> str: ...


class TwilioSmsProvider:
    """Twilio-backed SMS delivery (HTTP API via urllib — no extra dependency)."""

    def __init__(self, account_sid: str, auth_token: str, from_number: str):
        self._account_sid = account_sid
        self._auth_token = auth_token
        self._from = from_number

    def send(self, to: str, body: str) -> str:
        import json
        import urllib.parse
        import urllib.request
        import urllib.error

        url = f"https://api.twilio.com/2010-04-01/Accounts/{self._account_sid}/Messages.json"
        data = urllib.parse.urlencode(
            {"From": self._from, "To": to, "Body": body}
        ).encode("utf-8")
        request = urllib.request.Request(url, data=data)
        credentials = f"{self._account_sid}:{self._auth_token}"
        import base64

        request.add_header(
            "Authorization",
            "Basic " + base64.b64encode(credentials.encode("utf-8")).decode("ascii"),
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                payload = json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            logger.error(f"Twilio delivery to {to} failed: HTTP {exc.code}")
            raise DeliveryError(f"SMS delivery failed: HTTP {exc.code}") from exc
        except Exception as exc:
            logger.error(f"Twilio delivery to {to} failed: {type(exc).__name__}")
            raise DeliveryError(f"SMS delivery failed: {type(exc).__name__}") from exc
        return f"twilio:{payload.get('sid', 'ok')}"


def email_delivery_configured() -> bool:
    return bool(os.getenv("SMTP_HOST") and os.getenv("SMTP_USER") and os.getenv("SMTP_PASSWORD"))


def sms_delivery_configured() -> bool:
    return bool(
        os.getenv("TWILIO_ACCOUNT_SID")
        and os.getenv("TWILIO_AUTH_TOKEN")
        and os.getenv("TWILIO_FROM_NUMBER")
    )


def build_email_provider() -> Optional[EmailDeliveryProvider]:
    if not email_delivery_configured():
        return None
    return SmtpEmailProvider(
        host=os.environ["SMTP_HOST"],
        port=int(os.getenv("SMTP_PORT", "465")),
        username=os.environ["SMTP_USER"],
        password=os.environ["SMTP_PASSWORD"],
        from_address=os.getenv("SMTP_FROM") or os.environ["SMTP_USER"],
    )


def build_sms_provider() -> Optional[SmsDeliveryProvider]:
    if not sms_delivery_configured():
        return None
    return TwilioSmsProvider(
        account_sid=os.environ["TWILIO_ACCOUNT_SID"],
        auth_token=os.environ["TWILIO_AUTH_TOKEN"],
        from_number=os.environ["TWILIO_FROM_NUMBER"],
    )
