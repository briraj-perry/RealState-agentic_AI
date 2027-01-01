import httpx


def meta_error_code(error):
    """Never persist Meta's free text, tokens, URLs or recipient details."""
    if not isinstance(error, dict):
        return ""
    code, subcode = error.get("code"), error.get("error_subcode")
    if type(code) is not int or not 0 <= code <= 9999999:
        return ""
    suffix = f"/{subcode}" if type(subcode) is int and 0 <= subcode <= 9999999 else ""
    return f"Meta {code}{suffix}"


def send_failure(exc):
    if not isinstance(exc, httpx.HTTPStatusError):
        return "delivery_unknown", type(exc).__name__
    response = exc.response
    try:
        payload = response.json()
    except (ValueError, RecursionError):
        payload = None
    code = meta_error_code(payload.get("error")) if isinstance(payload, dict) else ""
    # Only an explicit Graph rejection is definitive. Never retry an ambiguous send.
    rejected = response.is_client_error and response.status_code != 408 and code
    return ("failed" if rejected else "delivery_unknown"), f"HTTP {response.status_code} {code}".strip()


class WhatsAppClient:
    def __init__(self, settings):
        self.settings = settings

    async def send(self, phone: str, text: str) -> str:
        return await self._send(phone, "text", {"preview_url": False, "body": text})

    async def send_template(self, phone: str, template: dict) -> str:
        return await self._send(phone, "template", template)

    async def _send(self, phone: str, message_type: str, content: dict) -> str:
        s = self.settings
        async with httpx.AsyncClient(timeout=30) as client:
            response = await client.post(
                f"https://graph.facebook.com/{s.whatsapp_graph_version}/{s.whatsapp_phone_number_id}/messages",
                headers={"Authorization": f"Bearer {s.whatsapp_access_token.get_secret_value()}"},
                json={
                    "messaging_product": "whatsapp",
                    "recipient_type": "individual",
                    "to": phone,
                    "type": message_type,
                    message_type: content,
                },
            )
            response.raise_for_status()
            return response.json()["messages"][0]["id"]
