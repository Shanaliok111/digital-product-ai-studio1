import os
import httpx
from fastapi import HTTPException


async def verify_supabase_user(access_token: str) -> dict:
    supabase_url = os.getenv("SUPABASE_URL", "").strip().rstrip("/")
    publishable_key = os.getenv("SUPABASE_PUBLISHABLE_KEY", "").strip()

    if not supabase_url or not publishable_key:
        raise HTTPException(
            status_code=503,
            detail="Supabase server configuration is incomplete."
        )

    if not access_token:
        raise HTTPException(status_code=401, detail="Login required.")

    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(
                f"{supabase_url}/auth/v1/user",
                headers={
                    "apikey": publishable_key,
                    "Authorization": f"Bearer {access_token}",
                },
            )
    except httpx.RequestError:
        raise HTTPException(
            status_code=503,
            detail="Could not verify login with Supabase."
        )

    if response.status_code != 200:
        raise HTTPException(status_code=401, detail="Invalid or expired login.")

    user = response.json()
    if not isinstance(user, dict) or not user.get("id"):
        raise HTTPException(status_code=401, detail="Invalid Supabase user.")

    return user


def is_owner(user: dict) -> bool:
    allowed_email = os.getenv("OWNER_EMAIL", "").strip().casefold()
    account_email = str(user.get("email") or "").strip().casefold()
    return bool(allowed_email and account_email and account_email == allowed_email)
