from fastapi import APIRouter

router = APIRouter()

# <Apple team ID>.<bundle ID> of the iOS app; must match frontend-ios/CHI.xcodeproj.
_IOS_APP_ID = "9VK2PHF5MP.com.jakemorales.cat-health-interface"


@router.get("/health")
def health_check():
    return {"status": "ok"}


@router.get("/.well-known/apple-app-site-association", include_in_schema=False)
def apple_app_site_association():
    """Confirms to iOS that the app may use passwords saved for this domain (password autofill).

    Apple's servers fetch this, so it must stay public, over HTTPS and without redirects.
    """
    return {"webcredentials": {"apps": [_IOS_APP_ID]}}
