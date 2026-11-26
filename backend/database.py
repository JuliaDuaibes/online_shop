import logging
import os
from contextlib import contextmanager

import pymysql
from fastapi import HTTPException
from pymysql.constants import CLIENT
from pymysql.cursors import DictCursor

logger = logging.getLogger(__name__)
IMAGE_CHUNK_BYTES = 64 * 1024


@contextmanager
def database_cursor():
    try:
        with pymysql.connect(
            host=os.environ.get("DB_HOST", "127.0.0.1"),
            port=int(os.environ.get("DB_PORT", "3306")),
            database=os.environ.get("DB_NAME", "online_shop"),
            user=os.environ["DB_USER"],
            password=os.environ.get("DB_PASSWORD", ""),
            charset="utf8mb4",
            binary_prefix=True,
            client_flag=CLIENT.FOUND_ROWS,
            connect_timeout=5,
            read_timeout=10,
            write_timeout=10,
            cursorclass=DictCursor,
        ) as connection:
            with connection.cursor() as cursor:
                yield cursor
            connection.commit()
    except pymysql.MySQLError as exc:
        error_code = exc.args[0] if exc.args and isinstance(exc.args[0], int) else None
        logger.error("Database operation failed (%s, MariaDB error %s)", type(exc).__name__, error_code)
        raise HTTPException(503, "Shop database is unavailable") from exc
    except (KeyError, ValueError) as exc:
        logger.error("Invalid database configuration (%s)", type(exc).__name__)
        raise HTTPException(503, "Shop database is unavailable") from exc
