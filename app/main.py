import logging
import os
import re
from fastapi import FastAPI, Depends, HTTPException, Header

app = FastAPI(title="FleetSec Telemetry API", version="1.0.0")

# V-10: Secreto cargado desde variable de entorno, nunca hardcoded
JWT_SECRET = os.getenv("JWT_SECRET", "")

# V-08: Filtro para redactar PII (placas, cédulas, tokens) en todos los logs
class PIISanitizerFilter(logging.Filter):
    PATTERNS = [
        (re.compile(r"\b[A-Z]{3}[- ]?\d{3}\b"), "[REDACTED_PLATE]"),
        (re.compile(r"\b\d{8,10}\b"), "[REDACTED_ID]"),
        (re.compile(r"Bearer\s+[A-Za-z0-9\-._~+/]+=*"), "Bearer [REDACTED_TOKEN]"),
    ]

    def filter(self, record: logging.LogRecord) -> bool:
        msg = str(record.getMessage())
        for pattern, replacement in self.PATTERNS:
            msg = pattern.sub(replacement, msg)
        record.msg = msg
        record.args = ()
        return True

logger = logging.getLogger("fleetsec")
handler = logging.StreamHandler()
handler.addFilter(PIISanitizerFilter())
logger.addHandler(handler)
logger.setLevel(logging.INFO)

def verify_token(authorization: str = Header(None)):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid token")
    return authorization.split(" ")[1]

@app.get("/health")
def health():
    return {"status": "ok"}

@app.get("/api/v1/vehicles/{vehicle_id}/telemetry")
def get_telemetry(vehicle_id: str, token: str = Depends(verify_token)):
    logger.info(f"Telemetry query for vehicle {vehicle_id} with Bearer {token}")
    return {"vehicle_id": vehicle_id, "speed_kmh": 62, "fuel_pct": 78}
