"""Async parameterized MariaDB access helpers for the Kajur RP Discord bot."""

import asyncio
import os
import time
from typing import Any, Optional

import pymysql
from pymysql.cursors import DictCursor


def _get_conn() -> pymysql.connections.Connection:
    return pymysql.connect(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=int(os.getenv("DB_PORT", "3306")),
        user=os.getenv("DB_USER", "samp"),
        password=os.getenv("DB_PASSWORD", ""),
        database=os.getenv("DB_NAME", "sengper"),
        charset="utf8mb4",
        cursorclass=DictCursor,
        autocommit=True,
        connect_timeout=5,
        read_timeout=10,
        write_timeout=10,
    )


def _ping_db_sync() -> bool:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT 1")
            cur.fetchone()
        return True
    finally:
        conn.close()


def _get_account_by_discord_sync(discord_id: str) -> Optional[dict[str, Any]]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT ID, Username, Password, Salt, VerifyCode, WhiteList, "
                "Banned, Admin, RegisterDate, LoginDate, DiscordID "
                "FROM `accounts` WHERE `DiscordID` = %s LIMIT 1",
                (str(discord_id),),
            )
            return cur.fetchone()
    finally:
        conn.close()


def _get_account_by_username_sync(username: str) -> Optional[dict[str, Any]]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT ID, Username, Password, Salt, VerifyCode, WhiteList, "
                "Banned, Admin, RegisterDate, LoginDate, DiscordID "
                "FROM `accounts` WHERE LOWER(`Username`) = LOWER(%s) LIMIT 1",
                (username,),
            )
            return cur.fetchone()
    finally:
        conn.close()


def _character_name_exists_sync(username: str) -> bool:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT 1 FROM `characters` WHERE LOWER(`Character`) = LOWER(%s) LIMIT 1",
                (username,),
            )
            return cur.fetchone() is not None
    finally:
        conn.close()


def _get_characters_by_username_sync(username: str) -> list[dict[str, Any]]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT `Character`, PlayingHours, Money, BankMoney, LastLogin, Admin, Faction "
                "FROM `characters` WHERE `Username` = %s ORDER BY `ID` ASC LIMIT 5",
                (username,),
            )
            return list(cur.fetchall())
    finally:
        conn.close()


def _create_ucp_account_sync(username: str, discord_id: str, verify_code: str) -> int:
    now_ts = int(time.time())
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO `accounts` "
                "(`Username`, `Password`, `Salt`, `Email`, `IP`, `RegisterDate`, `VerifyCode`, `WhiteList`, `DiscordID`) "
                "VALUES (%s, 'None', 'None', 'discord@greenline-rp.id', '0.0.0.0', %s, %s, 1, %s)",
                (username, now_ts, verify_code, str(discord_id)),
            )
            return int(cur.lastrowid)
    finally:
        conn.close()


def _reset_ucp_password_sync(discord_id: str, new_code: str) -> int:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            return cur.execute(
                "UPDATE `accounts` SET `Password` = 'None', `Salt` = 'None', `VerifyCode` = %s "
                "WHERE `DiscordID` = %s",
                (new_code, str(discord_id)),
            )
    finally:
        conn.close()


def _admin_set_whitelist_sync(username: str, status: int) -> int:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            return cur.execute(
                "UPDATE `accounts` SET `WhiteList` = %s WHERE LOWER(`Username`) = LOWER(%s)",
                (int(status), username),
            )
    finally:
        conn.close()


def _admin_unlink_discord_sync(username: str) -> int:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            return cur.execute(
                "UPDATE `accounts` SET `DiscordID` = '0' WHERE LOWER(`Username`) = LOWER(%s)",
                (username,),
            )
    finally:
        conn.close()


def _admin_delete_ucp_sync(username: str) -> tuple[bool, str]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT ID, Username FROM `accounts` WHERE LOWER(`Username`) = LOWER(%s) LIMIT 1",
                (username,),
            )
            row = cur.fetchone()
            if not row:
                return False, "Akun UCP tidak ditemukan."
            cur.execute(
                "SELECT COUNT(*) AS cnt FROM `characters` WHERE `Username` = %s",
                (row["Username"],),
            )
            cnt_row = cur.fetchone()
            if cnt_row and cnt_row["cnt"] > 0:
                return (
                    False,
                    f"UCP `{row['Username']}` masih memiliki {cnt_row['cnt']} karakter. Hapus karakter terlebih dahulu.",
                )
            cur.execute("DELETE FROM `accounts` WHERE `ID` = %s", (row["ID"],))
            return True, f"Akun UCP `{row['Username']}` (ID #{row['ID']}) berhasil dihapus."
    finally:
        conn.close()


async def ping_db() -> bool:
    return await asyncio.to_thread(_ping_db_sync)


async def get_account_by_discord(discord_id: str | int) -> Optional[dict[str, Any]]:
    return await asyncio.to_thread(_get_account_by_discord_sync, str(discord_id))


async def get_account_by_username(username: str) -> Optional[dict[str, Any]]:
    return await asyncio.to_thread(_get_account_by_username_sync, username)


async def character_name_exists(username: str) -> bool:
    return await asyncio.to_thread(_character_name_exists_sync, username)


async def get_characters_by_username(username: str) -> list[dict[str, Any]]:
    return await asyncio.to_thread(_get_characters_by_username_sync, username)


async def create_ucp_account(username: str, discord_id: str | int, verify_code: str) -> int:
    return await asyncio.to_thread(_create_ucp_account_sync, username, str(discord_id), verify_code)


async def reset_ucp_password(discord_id: str | int, new_code: str) -> int:
    return await asyncio.to_thread(_reset_ucp_password_sync, str(discord_id), new_code)


async def admin_set_whitelist(username: str, status: int) -> int:
    return await asyncio.to_thread(_admin_set_whitelist_sync, username, status)


async def admin_unlink_discord(username: str) -> int:
    return await asyncio.to_thread(_admin_unlink_discord_sync, username)


async def admin_delete_ucp(username: str) -> tuple[bool, str]:
    return await asyncio.to_thread(_admin_delete_ucp_sync, username)


def _ensure_donate_tables_sync() -> None:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "CREATE TABLE IF NOT EXISTS `kajur_donate_codes` ("
                "`id` INT AUTO_INCREMENT PRIMARY KEY,"
                "`code` VARCHAR(24) NOT NULL UNIQUE,"
                "`reward_type` VARCHAR(16) NOT NULL,"
                "`param1` INT NOT NULL DEFAULT 0,"
                "`param2` INT NOT NULL DEFAULT 0,"
                "`note` VARCHAR(128) NOT NULL DEFAULT '',"
                "`created_by` VARCHAR(64) NOT NULL DEFAULT 'System',"
                "`created_at` INT NOT NULL DEFAULT 0,"
                "`claimed` TINYINT NOT NULL DEFAULT 0,"
                "`claimed_by_char` INT NOT NULL DEFAULT 0,"
                "`claimed_by_name` VARCHAR(32) NOT NULL DEFAULT '',"
                "`claimed_at` INT NOT NULL DEFAULT 0"
                ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
            )
            cur.execute(
                "CREATE TABLE IF NOT EXISTS `kajur_donate_logs` ("
                "`id` INT AUTO_INCREMENT PRIMARY KEY,"
                "`char_id` INT NOT NULL DEFAULT 0,"
                "`char_name` VARCHAR(32) NOT NULL DEFAULT '',"
                "`action` VARCHAR(32) NOT NULL DEFAULT '',"
                "`detail` VARCHAR(128) NOT NULL DEFAULT '',"
                "`gold_delta` INT NOT NULL DEFAULT 0,"
                "`actor` VARCHAR(64) NOT NULL DEFAULT 'Self',"
                "`created_at` INT NOT NULL DEFAULT 0"
                ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
            )
            cur.execute(
                "CREATE TABLE IF NOT EXISTS `kajur_donate_meta` ("
                "`char_id` INT NOT NULL PRIMARY KEY,"
                "`cn_tickets` INT NOT NULL DEFAULT 0,"
                "`starter_claimed` TINYINT NOT NULL DEFAULT 0"
                ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
            )
    finally:
        conn.close()


def _create_donate_code_sync(
    code: str, reward_type: str, param1: int, param2: int, note: str, created_by: str
) -> int:
    now_ts = int(time.time())
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO `kajur_donate_codes` "
                "(`code`, `reward_type`, `param1`, `param2`, `note`, `created_by`, `created_at`, `claimed`) "
                "VALUES (%s, %s, %s, %s, %s, %s, %s, 0)",
                (code, reward_type.upper(), int(param1), int(param2), note[:120], created_by[:60], now_ts),
            )
            return int(cur.lastrowid)
    finally:
        conn.close()


def _list_active_donate_codes_sync(limit: int = 15) -> list[dict[str, Any]]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT `code`, `reward_type`, `param1`, `param2`, `note`, `created_by`, `created_at` "
                "FROM `kajur_donate_codes` WHERE `claimed` = 0 ORDER BY `id` DESC LIMIT %s",
                (int(limit),),
            )
            return list(cur.fetchall())
    finally:
        conn.close()


def _get_recent_donate_logs_sync(limit: int = 10) -> list[dict[str, Any]]:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT `char_name`, `action`, `detail`, `gold_delta`, `actor`, `created_at` "
                "FROM `kajur_donate_logs` ORDER BY `id` DESC LIMIT %s",
                (int(limit),),
            )
            return list(cur.fetchall())
    finally:
        conn.close()


def _delete_donate_code_sync(code: str) -> int:
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            return cur.execute("DELETE FROM `kajur_donate_codes` WHERE `code` = %s", (code,))
    finally:
        conn.close()


def _get_hero_status_sync() -> dict[str, Any]:
    now_ts = int(time.time())
    conn = _get_conn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT `char_name`, `helps_count`, `strikes`, `expires_at` "
                "FROM `kajur_hero_members` "
                "WHERE `status` = 'ACTIVE' AND `expires_at` > %s "
                "ORDER BY `id` ASC",
                (now_ts,),
            )
            holders = list(cur.fetchall())
            active_count = len(holders)
            return {
                "max_slots": 5,
                "active_count": active_count,
                "remaining_slots": max(0, 5 - active_count),
                "holders": holders,
                "now_ts": now_ts,
            }
    finally:
        conn.close()


async def ensure_donate_tables() -> None:
    await asyncio.to_thread(_ensure_donate_tables_sync)


async def create_donate_code(
    code: str, reward_type: str, param1: int, param2: int, note: str, created_by: str
) -> int:
    return await asyncio.to_thread(
        _create_donate_code_sync, code, reward_type, param1, param2, note, created_by
    )


async def list_active_donate_codes(limit: int = 15) -> list[dict[str, Any]]:
    return await asyncio.to_thread(_list_active_donate_codes_sync, limit)


async def get_recent_donate_logs(limit: int = 10) -> list[dict[str, Any]]:
    return await asyncio.to_thread(_get_recent_donate_logs_sync, limit)


async def delete_donate_code(code: str) -> int:
    return await asyncio.to_thread(_delete_donate_code_sync, code)


async def get_hero_status() -> dict[str, Any]:
    return await asyncio.to_thread(_get_hero_status_sync)
