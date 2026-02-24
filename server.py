from flask import Flask, request, jsonify, send_from_directory
import logging
import time
import traceback
from datetime import date, datetime
from functools import lru_cache
import hashlib

import pandas as pd

from llm_query import get_latest_account_row, get_bigquery_client, get_genai_client


# Logger configuration (moved above Timer class)
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s"
)
log = logging.getLogger("server")


app = Flask(__name__, static_folder="web", static_url_path="")

# Pre-initialize clients at startup to avoid cold start penalty
print("🔧 Initializing clients at startup...")
startup_time = time.time()
try:
    _startup_bq_client = get_bigquery_client()
    print(f"✅ BigQuery client initialized in {time.time() - startup_time:.3f}s")
    
    startup_time = time.time()
    _startup_genai_client = get_genai_client()
    print(f"✅ Gemini client initialized in {time.time() - startup_time:.3f}s")
except Exception as e:
    print(f"❌ Failed to initialize clients: {e}")

# Simple in-memory cache for recent requests (5 minutes TTL)
_cache = {}
_cache_ttl = 300  # 5 minutes

def get_cache_key(account_number):
    return f"account_{account_number}"

def is_cache_valid(timestamp):
    return time.time() - timestamp < _cache_ttl

class Timer:
    """Context manager for timing operations"""
    def __init__(self, name):
        self.name = name
        self.start_time = None
        self.elapsed = None
    
    def __enter__(self):
        self.start_time = time.time()
        return self
    
    def __exit__(self, *args):
        self.elapsed = time.time() - self.start_time
        log.info(f"⏱️  {self.name}: {self.elapsed:.3f}s")


def json_safe(obj):
    """
    Convierte valores no serializables / no-JSON (NaN, NaT, etc.) a formatos JSON-safe.
    - NaN/NaT -> None
    - datetime/date -> ISO string
    - dict/list/tuple -> recursivo
    """
    if obj is None:
        return None

    # datetime/date
    if isinstance(obj, (datetime, date)):
        return obj.isoformat()

    # dict/list
    if isinstance(obj, dict):
        return {k: json_safe(v) for k, v in obj.items()}

    if isinstance(obj, (list, tuple)):
        return [json_safe(v) for v in obj]

    # pandas/numpy missing values (NaN/NaT)
    try:
        if pd.isna(obj):
            return None
    except Exception:
        pass

    return obj


@app.get("/")
def home():
    log.info("Serving index.html")
    return send_from_directory("web", "index.html")


@app.get("/api/analyze")
def analyze():
    t0 = time.time()
    acct = request.args.get("account_number", "").strip()
    log.info(f"🚀 /api/analyze called account_number='{acct}' from {request.remote_addr}")

    # Timing: Input validation
    with Timer("Input validation"):
        if not acct.isdigit():
            log.warning("Invalid account_number (not digits)")
            return jsonify({"error": "account_number debe ser un entero positivo"}), 400
        account_number = int(acct)
        cache_key = get_cache_key(account_number)

    # Timing: Cache lookup
    with Timer("Cache lookup") as cache_timer:
        if cache_key in _cache:
            cached_data, timestamp = _cache[cache_key]
            if is_cache_valid(timestamp):
                elapsed = time.time() - t0
                log.info(f"✅ Returning CACHED response in {elapsed:.3f}s (cache hit: {cache_timer.elapsed:.3f}s)")
                return jsonify(cached_data)
            else:
                # Remove expired cache entry
                del _cache[cache_key]
                log.info("🗑️  Removed expired cache entry")

    try:
        # Timing: BigQuery + Gemini call
        with Timer("BigQuery + Gemini execution") as api_timer:
            log.info(f"📊 Calling BigQuery + Gemini API for account_number={account_number}")
            df = get_latest_account_row(account_number)
            log.info(f"📈 Query finished. Rows returned: {len(df)}")

        if df.empty:
            log.warning(f"❌ No records found for account_number={account_number}")
            return jsonify({"error": f"No records found for account_number={account_number}"}), 404

        # Timing: Data processing
        with Timer("Data processing and serialization") as processing_timer:
            row = df.iloc[0].to_dict()
            analysis = row.get("gemini_analysis", "") or ""
            fields = {k: json_safe(v) for k, v in row.items() if k != "gemini_analysis"}

            response_data = {
                "account_number": account_number,
                "analysis": analysis,
                "fields": fields
            }

        # Timing: Cache storage
        with Timer("Cache storage") as cache_store_timer:
            _cache[cache_key] = (response_data, time.time())
            
            # Clean old cache entries (simple cleanup)
            if len(_cache) > 100:  # Keep cache size reasonable
                current_time = time.time()
                expired_keys = [
                    k for k, (_, timestamp) in _cache.items() 
                    if current_time - timestamp > _cache_ttl
                ]
                for k in expired_keys:
                    del _cache[k]
                if expired_keys:
                    log.info(f"🧹 Cleaned {len(expired_keys)} expired cache entries")

        elapsed = time.time() - t0
        
        # Performance summary
        log.info(f"📊 PERFORMANCE BREAKDOWN:")
        log.info(f"   • BigQuery+Gemini: {api_timer.elapsed:.3f}s ({api_timer.elapsed/elapsed*100:.1f}%)")
        log.info(f"   • Data processing: {processing_timer.elapsed:.3f}s ({processing_timer.elapsed/elapsed*100:.1f}%)")
        log.info(f"   • Cache storage: {cache_store_timer.elapsed:.3f}s ({cache_store_timer.elapsed/elapsed*100:.1f}%)")
        log.info(f"✅ TOTAL response time: {elapsed:.3f}s")

        return jsonify(response_data)

    except Exception as e:
        elapsed = time.time() - t0
        log.error(f"❌ ERROR in /api/analyze after {elapsed:.3f}s: {repr(e)}")
        log.error(traceback.format_exc())
        return jsonify({"error": "Internal server error", "detail": str(e)}), 500


if __name__ == "__main__":
    import os
    port = int(os.environ.get("PORT", 8080))
    app.run(host="0.0.0.0", port=port, debug=False)
