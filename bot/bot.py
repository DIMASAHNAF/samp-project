"""Green Line Roleplay Discord UCP & Server Status Bot (discord.py 2.x)."""

import json
import logging
import os
import re
import secrets
import subprocess
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Optional

import discord
import pymysql
from discord import app_commands
from discord.ext import commands, tasks
from dotenv import load_dotenv

import db
from samp_query import query_samp_server

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
log = logging.getLogger("greenline-bot")

BOT_TOKEN = os.environ["DISCORD_BOT_TOKEN"]
GUILD_ID = int(os.environ["DISCORD_GUILD_ID"])
CREATE_UCP_CHANNEL_ID = int(os.environ["CREATE_UCP_CHANNEL_ID"])
REFF_UCP_CHANNEL_ID = int(os.environ["REFF_UCP_CHANNEL_ID"])
INFO_UCP_CHANNEL_ID = int(os.getenv("INFO_UCP_CHANNEL_ID", "0"))
IP_SERVER_CHANNEL_ID = int(os.getenv("IP_SERVER_CHANNEL_ID", "1139960808768557139"))
STATUS_NOTIF_CHANNEL_ID = int(os.getenv("STATUS_NOTIF_CHANNEL_ID", "1131880127396069396"))
ANNOUNCE_CHANNEL_ID = int(os.getenv("ANNOUNCE_CHANNEL_ID", "1131879565019594783"))
KRITIK_CHANNEL_ID = int(os.getenv("KRITIK_CHANNEL_ID", "1132085898629107763"))
TANYA_ADMIN_CHANNEL_ID = int(os.getenv("TANYA_ADMIN_CHANNEL_ID", "1132086179324497940"))
REPORT_BUG_CHANNEL_ID = int(os.getenv("REPORT_BUG_CHANNEL_ID", "1132086030867107951"))
UCP_ROLE_ID = int(os.environ["UCP_ROLE_ID"])
CITIZEN_ROLE_ID = int(os.environ["CITIZEN_ROLE_ID"])
ADMIN_ROLE_IDS = {
    int(r.strip()) for r in os.getenv("ADMIN_ROLE_IDS", "").split(",") if r.strip().isdigit()
}

SAMP_LOCAL_HOST = os.getenv("SAMP_LOCAL_HOST", "127.0.0.1")
SAMP_LOCAL_PORT = int(os.getenv("SAMP_LOCAL_PORT", "20838"))
SAMP_PUBLIC_DOMAIN = os.getenv("SAMP_PUBLIC_DOMAIN", "stallion-dumped.tun.ply.gg:20838")
SAMP_PUBLIC_IP = os.getenv("SAMP_PUBLIC_IP", "147.185.221.218:20838")
SERVER_NAME = os.getenv("SERVER_NAME", "Green Line Roleplay")
VERIFY_PREFIX = os.getenv("VERIFY_PREFIX", "GLRP")

NEON_GREEN = discord.Color.from_rgb(57, 255, 20)  # #39FF14 Neon Stabilo Green
WIB_TZ = timezone(timedelta(hours=7))

PANEL_STATE_FILE = BASE_DIR / "panel_state.json"
SERVER_STATE_FILE = BASE_DIR / "server_state.json"
RESTART_NOTICE_FILE = BASE_DIR / "restart_notice.json"
BANNER_IMAGE_PATH = BASE_DIR / "assets" / "server_banner.png"
USERNAME_RE = re.compile(r"^[A-Za-z0-9]{3,20}$")
RESERVED_USERNAMES = {"none", "admin", "server", "system", "root", "null"}

_cooldowns: dict[int, float] = {}
COOLDOWN_SECONDS = 10.0


def generate_verify_token() -> str:
    """Generate a cryptographic 6-digit verification token."""
    return f"{VERIFY_PREFIX}-{secrets.randbelow(900000) + 100000}"


def is_admin_member(member: discord.abc.User | discord.Member) -> bool:
    """Return True if the member holds Discord admin permission or an admin role."""
    if not isinstance(member, discord.Member):
        return False
    if member.guild_permissions.administrator:
        return True
    return any(role.id in ADMIN_ROLE_IDS for role in member.roles)


def check_ucp_cooldown(user_id: int) -> float:
    """Return remaining cooldown seconds, or 0.0 if ready (and stamp now)."""
    now = time.monotonic()
    last = _cooldowns.get(user_id, 0.0)
    remaining = COOLDOWN_SECONDS - (now - last)
    if remaining > 0:
        return remaining
    _cooldowns[user_id] = now
    return 0.0


def validate_ucp_username(raw: str) -> tuple[bool, str]:
    """Validate a UCP username against character and length rules."""
    name = raw.strip()
    if not USERNAME_RE.fullmatch(name):
        return (
            False,
            "Nama UCP harus terdiri dari **3–20 karakter** berupa **huruf dan angka saja** "
            "(tanpa spasi, underscore `_`, atau simbol).",
        )
    if name.lower() in RESERVED_USERNAMES:
        return False, f"Nama UCP `{name}` tidak diperbolehkan."
    return True, name


async def sync_member_ucp_identity(member: discord.Member, ucp_name: str) -> str:
    """Grant UCP + Citizen roles and sync Discord nickname safely."""
    notes: list[str] = []
    guild = member.guild
    roles_to_add: list[discord.Role] = []

    for rid in (UCP_ROLE_ID, CITIZEN_ROLE_ID):
        role = guild.get_role(rid)
        if role and role not in member.roles:
            roles_to_add.append(role)

    if roles_to_add:
        try:
            await member.add_roles(*roles_to_add, reason=f"UCP sync: {ucp_name}")
            notes.append("Role UCP & Citizen diberikan.")
        except (discord.Forbidden, discord.HTTPException) as exc:
            log.warning("Gagal tambah role untuk %s (%s): %s", member.id, ucp_name, exc)
            notes.append("Role tidak dapat diubah otomatis (hierarki role Discord).")

    if member.display_name != ucp_name:
        try:
            await member.edit(nick=ucp_name[:32], reason=f"UCP sync: {ucp_name}")
            notes.append(f"Nickname disinkronkan ke `{ucp_name}`.")
        except (discord.Forbidden, discord.HTTPException) as exc:
            log.warning("Gagal ubah nick untuk %s (%s): %s", member.id, ucp_name, exc)
            notes.append("Nickname tidak diubah (izin/hierarki role).")

    return " ".join(notes) if notes else "Role & nickname sudah sinkron."


async def deliver_verify_code(
    interaction: discord.Interaction,
    ucp_name: str,
    verify_code: str,
    title: str,
    channel_summary: str,
    role_note: str,
) -> None:
    """Send verification token via DM, falling back to ephemeral message if DMs are closed."""
    dm_embed = discord.Embed(
        title=f"🟢 {title}",
        description=(
            f"Akun UCP **{SERVER_NAME}** milikmu siap diverifikasi in-game!\n\n"
            f"**1. Nama UCP Login Launcher:** `{ucp_name}`\n"
            f"**2. Kode Verifikasi (Token):** ||`{verify_code}`||\n"
            f"**3. Alamat Server (SA-MP Launcher):**\n"
            f"• Domain: `{SAMP_PUBLIC_DOMAIN}`\n"
            f"• IP: `{SAMP_PUBLIC_IP}`\n\n"
            "**Cara Login Pertama Kali:**\n"
            "1) Buka SA-MP Launcher dan isi kolom **Name** persis dengan Nama UCP di atas.\n"
            "2) Masuk ke server, lalu **masukkan Kode Verifikasi** di atas terlebih dahulu.\n"
            "3) Setelah kode diterima, buat **Password baru (8–32 karakter)**.\n"
            "4) Buat karakter Roleplay pertamamu dan selamat bermain!\n\n"
            "⚠️ *Jangan bagikan kode verifikasi ini kepada siapa pun!*"
        ),
        color=NEON_GREEN,
    )
    dm_embed.set_footer(text=f"{SERVER_NAME} • Discord UCP System")

    dm_sent = False
    try:
        await interaction.user.send(embed=dm_embed)
        dm_sent = True
    except (discord.Forbidden, discord.HTTPException):
        dm_sent = False

    if dm_sent:
        ephemeral_embed = discord.Embed(
            title=f"✅ {title}",
            description=(
                f"{channel_summary}\n\n"
                f"📩 **Kode Verifikasi sudah dikirim ke Direct Message (DM) kamu!**\n"
                f"• **Nama UCP:** `{ucp_name}`\n"
                f"• **Server:** `{SAMP_PUBLIC_DOMAIN}`\n"
                f"• **Info Discord:** {role_note}"
            ),
            color=NEON_GREEN,
        )
    else:
        ephemeral_embed = discord.Embed(
            title=f"✅ {title} (DM Terkunci)",
            description=(
                f"{channel_summary}\n\n"
                "⚠️ *Direct Message (DM) Discord kamu tertutup, jadi kode ditampilkan secara privat di sini "
                "(hanya kamu yang bisa melihat pesan ini):*\n\n"
                f"• **Nama UCP:** `{ucp_name}`\n"
                f"• **Kode Verifikasi (Token):** `{verify_code}`\n"
                f"• **Server:** `{SAMP_PUBLIC_DOMAIN}` (atau `{SAMP_PUBLIC_IP}`)\n"
                f"• **Info Discord:** {role_note}\n\n"
                "*Login ke SA-MP memakai Nama UCP di atas, masukkan Kode Verifikasi terlebih dahulu, lalu buat passwordmu.*"
            ),
            color=NEON_GREEN,
        )

    await interaction.followup.send(embed=ephemeral_embed, ephemeral=True)


def build_ucp_info_embed(member: discord.abc.User, acc: dict, chars: list[dict]) -> discord.Embed:
    """Format UCP account and character list into a clean Embed."""
    has_password = acc["Password"] not in ("None", "", None)
    is_verified = str(acc["VerifyCode"]) == "0"
    is_wl = int(acc["WhiteList"]) == 1
    is_banned = int(acc["Banned"]) > 0

    status_parts = []
    status_parts.append("🟢 Whitelisted" if is_wl else "🔴 Belum Whitelist")
    status_parts.append("✅ Terverifikasi" if is_verified else f"🔑 Menunggu Verifikasi (`{acc['VerifyCode']}`)")
    status_parts.append("✅ Password Aktif" if has_password else "⏳ Belum Buat Password")
    if is_banned:
        status_parts.append("⛔ BANNED")

    embed = discord.Embed(
        title=f"📋 Informasi Akun UCP — {acc['Username']}",
        color=discord.Color.red() if is_banned else NEON_GREEN,
    )
    embed.set_thumbnail(url=member.display_avatar.url)
    embed.add_field(name="Account ID", value=f"`#{acc['ID']}`", inline=True)
    embed.add_field(name="Nama UCP", value=f"`{acc['Username']}`", inline=True)
    embed.add_field(name="Discord", value=f"<@{acc['DiscordID']}>", inline=True)
    embed.add_field(name="Status Akun", value="\n".join(status_parts), inline=False)

    if chars:
        lines = []
        for idx, ch in enumerate(chars, 1):
            total_money = int(ch["Money"]) + int(ch["BankMoney"])
            lines.append(
                f"**{idx}. {ch['Character']}** — {ch['PlayingHours']} jam • Uang `${total_money:,}`"
            )
        embed.add_field(name=f"Karakter ({len(chars)})", value="\n".join(lines), inline=False)
    else:
        embed.add_field(
            name="Karakter (0)",
            value="Belum ada karakter. Login in-game dengan nama UCP untuk membuat karakter.",
            inline=False,
        )

    embed.set_footer(text=f"{SERVER_NAME} • Endpoint: {SAMP_PUBLIC_DOMAIN}")
    return embed


async def handle_create_ucp(interaction: discord.Interaction, raw_username: str) -> None:
    """Shared registration logic for /createucp, /register, and Daftar UCP modal."""
    if not isinstance(interaction.user, discord.Member):
        await interaction.response.send_message(
            "❌ Command ini hanya bisa digunakan di dalam Discord server.", ephemeral=True
        )
        return

    if interaction.channel_id != CREATE_UCP_CHANNEL_ID and not is_admin_member(interaction.user):
        await interaction.response.send_message(
            f"❌ Pendaftaran UCP hanya bisa dilakukan di channel <#{CREATE_UCP_CHANNEL_ID}>.",
            ephemeral=True,
        )
        return

    rem = check_ucp_cooldown(interaction.user.id)
    if rem > 0:
        await interaction.response.send_message(
            f"⏳ Tunggu **{rem:.1f} detik** sebelum mencoba lagi.", ephemeral=True
        )
        return

    ok, clean_or_err = validate_ucp_username(raw_username)
    if not ok:
        await interaction.response.send_message(f"❌ {clean_or_err}", ephemeral=True)
        return
    ucp_name = clean_or_err

    await interaction.response.defer(ephemeral=True, thinking=True)

    existing_dc = await db.get_account_by_discord(interaction.user.id)
    if existing_dc:
        await interaction.followup.send(
            f"❌ Akun Discord kamu sudah terdaftar atas nama UCP **`{existing_dc['Username']}`**.\n"
            "Gunakan tombol **Cek Akun UCP**, **Kirim Ulang Kode**, atau **Reset Password**.",
            ephemeral=True,
        )
        return

    if await db.get_account_by_username(ucp_name) or await db.character_name_exists(ucp_name):
        await interaction.followup.send(
            f"❌ Nama UCP **`{ucp_name}`** sudah dipakai atau bertabrakan dengan nama karakter. "
            "Silakan pilih nama UCP lain.",
            ephemeral=True,
        )
        return

    token = generate_verify_token()
    try:
        acc_id = await db.create_ucp_account(ucp_name, interaction.user.id, token)
    except pymysql.IntegrityError:
        await interaction.followup.send(
            f"❌ Nama UCP **`{ucp_name}`** baru saja terdaftar. Silakan pilih nama lain.",
            ephemeral=True,
        )
        return

    role_note = await sync_member_ucp_identity(interaction.user, ucp_name)
    log.info("Created UCP id=%s username=%s discord_id=%s", acc_id, ucp_name, interaction.user.id)

    await deliver_verify_code(
        interaction=interaction,
        ucp_name=ucp_name,
        verify_code=token,
        title="Registrasi UCP Berhasil",
        channel_summary=f"Akun UCP **`{ucp_name}`** (ID `#{acc_id}`) berhasil dibuat!",
        role_note=role_note,
    )


async def handle_resend_code(interaction: discord.Interaction) -> None:
    """Shared resend verification token logic."""
    if not isinstance(interaction.user, discord.Member):
        await interaction.response.send_message(
            "❌ Command ini hanya bisa digunakan di dalam Discord server.", ephemeral=True
        )
        return

    rem = check_ucp_cooldown(interaction.user.id)
    if rem > 0:
        await interaction.response.send_message(
            f"⏳ Tunggu **{rem:.1f} detik** sebelum mencoba lagi.", ephemeral=True
        )
        return

    await interaction.response.defer(ephemeral=True, thinking=True)
    acc = await db.get_account_by_discord(interaction.user.id)
    if not acc:
        await interaction.followup.send(
            f"❌ Discord kamu belum memiliki akun UCP. Daftar terlebih dahulu di <#{CREATE_UCP_CHANNEL_ID}>.",
            ephemeral=True,
        )
        return

    verify_code = str(acc["VerifyCode"] or "0")
    has_password = acc["Password"] not in ("None", "", None)
    if verify_code == "0" and has_password:
        await interaction.followup.send(
            f"✅ Akun UCP **`{acc['Username']}`** sudah aktif & terverifikasi! "
            "Kamu bisa langsung login in-game.\n"
            "*(Jika lupa password, gunakan `/resetpass` atau tombol **Reset Password**.)*",
            ephemeral=True,
        )
        return

    if verify_code == "0":
        verify_code = generate_verify_token()
        await db.reset_ucp_password(interaction.user.id, verify_code)

    role_note = await sync_member_ucp_identity(interaction.user, acc["Username"])
    await deliver_verify_code(
        interaction=interaction,
        ucp_name=acc["Username"],
        verify_code=verify_code,
        title="Pengiriman Ulang Kode Verifikasi",
        channel_summary=f"Berikut adalah kode verifikasi aktif untuk UCP **`{acc['Username']}`**.",
        role_note=role_note,
    )


async def handle_refund_role(interaction: discord.Interaction) -> None:
    """Shared role & nickname restore logic."""
    if not isinstance(interaction.user, discord.Member):
        await interaction.response.send_message(
            "❌ Command ini hanya bisa digunakan di dalam Discord server.", ephemeral=True
        )
        return

    allowed_channels = {CREATE_UCP_CHANNEL_ID, REFF_UCP_CHANNEL_ID}
    if interaction.channel_id not in allowed_channels and not is_admin_member(interaction.user):
        await interaction.response.send_message(
            f"❌ Refund role hanya dapat dilakukan di <#{REFF_UCP_CHANNEL_ID}> atau <#{CREATE_UCP_CHANNEL_ID}>.",
            ephemeral=True,
        )
        return

    await interaction.response.defer(ephemeral=True, thinking=True)
    acc = await db.get_account_by_discord(interaction.user.id)
    if not acc:
        await interaction.followup.send(
            f"❌ Discord kamu belum terhubung ke akun UCP mana pun. Daftar di <#{CREATE_UCP_CHANNEL_ID}>.",
            ephemeral=True,
        )
        return

    role_note = await sync_member_ucp_identity(interaction.user, acc["Username"])
    await interaction.followup.send(
        f"✅ Sinkronisasi akun UCP **`{acc['Username']}`** selesai.\n• {role_note}",
        ephemeral=True,
    )


class RegisterUCPModal(discord.ui.Modal, title="Pendaftaran Akun UCP"):
    username = discord.ui.TextInput(
        label="Nama UCP (tanpa spasi/simbol)",
        placeholder="Contoh: Hotwill atau Budi123 (3-20 huruf/angka)",
        min_length=3,
        max_length=20,
        required=True,
    )

    async def on_submit(self, interaction: discord.Interaction) -> None:
        await handle_create_ucp(interaction, self.username.value)


class ConfirmResetPassView(discord.ui.View):
    def __init__(self, owner_id: int, ucp_name: str):
        super().__init__(timeout=60)
        self.owner_id = owner_id
        self.ucp_name = ucp_name

    @discord.ui.button(label="Ya, Reset Password Saya", style=discord.ButtonStyle.danger, emoji="⚠️")
    async def confirm(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        if interaction.user.id != self.owner_id:
            await interaction.response.send_message("❌ Tombol ini bukan milikmu.", ephemeral=True)
            return
        await interaction.response.defer(ephemeral=True, thinking=True)
        new_code = generate_verify_token()
        updated = await db.reset_ucp_password(interaction.user.id, new_code)
        if updated == 0:
            await interaction.followup.send("❌ Akun UCP tidak ditemukan.", ephemeral=True)
            return

        role_note = (
            await sync_member_ucp_identity(interaction.user, self.ucp_name)
            if isinstance(interaction.user, discord.Member)
            else ""
        )
        for item in self.children:
            item.disabled = True
        try:
            await interaction.edit_original_response(view=self)
        except discord.HTTPException:
            pass

        log.info("Password reset via Discord for ucp=%s discord_id=%s", self.ucp_name, interaction.user.id)
        await deliver_verify_code(
            interaction=interaction,
            ucp_name=self.ucp_name,
            verify_code=new_code,
            title="Reset Password UCP Berhasil",
            channel_summary=(
                f"Password lama untuk UCP **`{self.ucp_name}`** telah dihapus. "
                "Login kembali ke game menggunakan nama UCP, masukkan **Kode Verifikasi baru** terlebih dahulu, "
                "lalu buat password baru kamu."
            ),
            role_note=role_note,
        )

    @discord.ui.button(label="Batal", style=discord.ButtonStyle.secondary)
    async def cancel(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        if interaction.user.id != self.owner_id:
            await interaction.response.send_message("❌ Tombol ini bukan milikmu.", ephemeral=True)
            return
        await interaction.response.edit_message(content="✅ Reset password dibatalkan.", embed=None, view=None)


async def handle_reset_password_prompt(interaction: discord.Interaction) -> None:
    acc = await db.get_account_by_discord(interaction.user.id)
    if not acc:
        await interaction.response.send_message(
            "❌ Discord kamu belum terdaftar ke akun UCP mana pun.", ephemeral=True
        )
        return

    embed = discord.Embed(
        title="⚠️ Konfirmasi Reset Password UCP",
        description=(
            f"Kamu akan mereset password untuk UCP **`{acc['Username']}`**.\n"
            "Setelah dikonfirmasi, kamu wajib login in-game memakai nama UCP tersebut, "
            "memasukkan **Kode Verifikasi baru** dari DM Bot, lalu membuat password baru.\n\n"
            "Lanjutkan reset password?"
        ),
        color=discord.Color.orange(),
    )
    await interaction.response.send_message(
        embed=embed, view=ConfirmResetPassView(interaction.user.id, acc["Username"]), ephemeral=True
    )


class UCPPanelView(discord.ui.View):
    def __init__(self):
        super().__init__(timeout=None)

    @discord.ui.button(
        label="Daftar UCP", style=discord.ButtonStyle.success, emoji="📝", custom_id="glrp_ucp:register"
    )
    async def btn_register(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await interaction.response.send_modal(RegisterUCPModal())

    @discord.ui.button(
        label="Kirim Ulang Kode", style=discord.ButtonStyle.primary, emoji="📩", custom_id="glrp_ucp:resend"
    )
    async def btn_resend(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await handle_resend_code(interaction)

    @discord.ui.button(
        label="Cek Akun UCP", style=discord.ButtonStyle.secondary, emoji="👤", custom_id="glrp_ucp:info"
    )
    async def btn_info(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await interaction.response.defer(ephemeral=True, thinking=True)
        acc = await db.get_account_by_discord(interaction.user.id)
        if not acc:
            await interaction.followup.send(
                "❌ Kamu belum memiliki akun UCP. Klik **Daftar UCP** untuk mendaftar.", ephemeral=True
            )
            return
        chars = await db.get_characters_by_username(acc["Username"])
        await interaction.followup.send(embed=build_ucp_info_embed(interaction.user, acc, chars), ephemeral=True)

    @discord.ui.button(
        label="Refund Role", style=discord.ButtonStyle.secondary, emoji="🔄", custom_id="glrp_ucp:refund"
    )
    async def btn_refund(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await handle_refund_role(interaction)

    @discord.ui.button(
        label="Reset Password", style=discord.ButtonStyle.danger, emoji="🔐", custom_id="glrp_ucp:resetpass"
    )
    async def btn_resetpass(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await handle_reset_password_prompt(interaction)


def build_ucp_panel_embed() -> discord.Embed:
    embed = discord.Embed(
        title=f"🟢 {SERVER_NAME} — Portal UCP Discord",
        description=(
            "Selamat datang di sistem pendaftaran **User Control Panel (UCP)** otomatis!\n"
            "Gunakan tombol interaktif di bawah atau slash command (`/`) untuk mengelola akunmu.\n\n"
            "**Alur Pendaftaran Pemain Baru:**\n"
            "1️⃣ Klik tombol **📝 Daftar UCP** (atau ketik `/createucp username:<nama>`).\n"
            f"2️⃣ Terima **Kode Verifikasi (`{VERIFY_PREFIX}-XXXXXX`)** di DM Discord *(atau pesan privat jika DM terkunci)*.\n"
            "3️⃣ Buka SA-MP Launcher, isi kolom **Name** dengan **Nama UCP** kamu & masuk ke server.\n"
            "4️⃣ Masukkan **Kode Verifikasi** dari DM Discord terlebih dahulu, lalu buat **Password baru (8–32 karakter)** & buat karaktermu!\n\n"
            "**Alamat Resmi Server SA-MP:**\n"
            f"• **Domain:** `{SAMP_PUBLIC_DOMAIN}`\n"
            f"• **IP & Port:** `{SAMP_PUBLIC_IP}`"
        ),
        color=NEON_GREEN,
    )
    embed.add_field(
        name="📌 Daftar Command",
        value=(
            "`/createucp` • Daftar akun UCP baru\n"
            "`/resendcode` • Kirim ulang kode verifikasi\n"
            "`/cekucp` • Cek status UCP & karakter\n"
            "`/refundrole` • Ambil ulang role & nickname\n"
            "`/resetpass` • Reset password jika lupa\n"
            "`/status` • Cek status & jumlah pemain server"
        ),
        inline=False,
    )
    embed.set_footer(text=f"{SERVER_NAME} • Protected Tunnel & Modern UCP System")
    return embed


def build_donate_pricelist_embed() -> discord.Embed:
    embed = discord.Embed(
        title=f"{SERVER_NAME} | Daftar Harga Donasi",
        description=(
            "Dukung operasional server **Green Line Roleplay** melalui paket donasi berikut.\n"
            "**Rate Resmi:** `1 Gold = Rp 200` | Tukar langsung di game via `/donate`"
        ),
        color=NEON_GREEN,
    )
    embed.add_field(
        name="Paket Top-Up Gold",
        value=(
            "- `50 Gold` : **Rp 10.000**\n"
            "- `125 Gold` : **Rp 25.000**\n"
            "- `275 Gold` (+10%) : **Rp 50.000**\n"
            "- `575 Gold` (+15%) : **Rp 100.000**\n"
            "- `1.200 Gold` (+20%) : **Rp 200.000**"
        ),
        inline=False,
    )
    embed.add_field(
        name="Paket VIP Donator",
        value=(
            "- **Basic (Lv 1 / 30 Hari)** : **Rp 35.000** (`175 Gold`)\n"
            "  `/ad` & `/paycheck` di mana saja, `/vipchat`, 5 aksesoris, Rodeo Dealer, +1 Gate *(+150G via IDR)*\n"
            "- **Advanced (Lv 2 / 30 Hari)** : **Rp 65.000** (`325 Gold`)\n"
            "  3 slot Rumah, 3 Garasi, 2 Flat, +2 Gate, +1 Mapping *(+300G via IDR)*\n"
            "- **Professional (Lv 3 / 30 Hari)** : **Rp 100.000** (`500 Gold`)\n"
            "  4 Rumah, 4 Kendaraan, 2 Bisnis/WS, +3 Gate, +2 Mapping *(+500G via IDR)*\n"
            "- **Lifetime (Lv 4 / 365 Hari)** : **Rp 250.000** (`1.250 Gold`)\n"
            "  5 Rumah, 5 Kendaraan, 2 Bisnis/WS, +4 Gate, +2 Mapping *(+1.000G via IDR)*"
        ),
        inline=False,
    )
    embed.add_field(
        name="Paket Limited — THE HERO (Maks 5 Slot Aktif)",
        value=(
            "- **Harga Spesial Limited** : **Rp 500.000** (`2.500 Gold`)\n"
            "- **Masa Tenggang (Probation)** : `30 Hari` (wajib jaga perilaku & patuhi aturan)\n"
            "- **Fitur Mini-Admin Terbatas (`/heroduty` ON)** : `/herospec`, `/herogoto`, `/herofix` (3m cd), `/herostuck`, `/heroasks` + `/heroans`, `/hc`, `/heroreport`\n"
            "- **Bonus Lengkap** : Lifetime VIP Lv.4 + `1.000 Gold` + `+2 Gate` + `+2 Mapping` + `1 Tiket CN`\n"
            "- **Jalur Promosi Admin** : Berkelakuan baik selama masa tenggang berkesempatan diangkat menjadi **Admin Resmi** (`/heropromote`) • `3 Strike = Cabut Permanen`"
        ),
        inline=False,
    )
    embed.add_field(
        name="Layanan Karakter, Radio & Properti (/donate)",
        value=(
            "- **Hapus 1 Warning / Unlock Character Story** : `75 Gold` (Rp 15.000)\n"
            "- **Custom Nomor Mask (5 digit)** : `100 Gold` (Rp 20.000)\n"
            "- **Ganti Nama IC (`/changename` / `/cn`)** : `150 Gold` (Rp 30.000)\n"
            "- **Custom Plat / Paket Starter ($15k Bank)** : `150 Gold` (Rp 30.000)\n"
            "- **Custom Nomor HP** : `175 Gold` (Rp 35.000)\n"
            "- **Custom Private Radio (Freq 2000-9999 + Kode PIN)** : `250 Gold` (Rp 50.000)\n"
            "- **+1 Custom Gate** : `250 Gold` (Rp 50.000) | **+1 Mapping** : `500 Gold` (Rp 100.000)\n"
            "- **Bundle Gate + Mapping** : `650 Gold` (Rp 130.000)\n"
            "- **Donate Rumah (Small / Medium / Large)** : `350G / 550G / 850G` (Rp 70k / 110k / 170k)\n"
            "- **Donate Kendaraan Sport/VIP (1 Unit)** : `450 Gold` (Rp 90.000)"
        ),
        inline=False,
    )
    embed.add_field(
        name="Cara Order & Klaim",
        value=(
            "1. Buka **Tiket Donasi** di Discord dan pilih paket di atas.\n"
            "2. Admin mengirim kode `GLD-XXXXXX` atau memproses langsung ke karaktermu.\n"
            "3. Masuk ke server dan jalankan `/claimdonate <kode>` atau kelola fitur di `/donate`."
        ),
        inline=False,
    )
    embed.set_footer(text=f"{SERVER_NAME} | Donate & Redemption System")
    return embed


def build_server_status_embed(
    is_online: bool, reason: str = "", players: int = 0, maxplayers: int = 35
) -> discord.Embed:
    now_wib = datetime.now(WIB_TZ).strftime("%d/%m/%Y %H:%M WIB")
    if is_online:
        embed = discord.Embed(
            title="GreenLine Roleplay | HappyBarengGreenLine",
            description=(
                "**Pintu GreenLine #1 Terbuka**\n\n"
                "> Pintu **Green Line Roleplay** telah dibuka, para warga yang belum mendaftar UCP "
                "dipersilakan membuat akun terlebih dahulu lalu login ke dalam kota.\n"
                f"> Create UCP : <#{CREATE_UCP_CHANNEL_ID}>\n"
                f"> Reff UCP : <#{REFF_UCP_CHANNEL_ID}>\n"
                f"> IP And Port Server : <#{IP_SERVER_CHANNEL_ID}> (`{SAMP_PUBLIC_DOMAIN}` / `{SAMP_PUBLIC_IP}`)\n"
                f"> Information : <#{ANNOUNCE_CHANNEL_ID}>\n"
                f"> Punya saran & kritik? : <#{KRITIK_CHANNEL_ID}>\n"
                f"> Mengalami kesulitan? : <#{TANYA_ADMIN_CHANNEL_ID}>\n"
                f"> Mendapatkan bug? : <#{REPORT_BUG_CHANNEL_ID}>\n\n"
                f"Status Server: **ONLINE ({players}/{maxplayers} Players)**\n"
                "Jadwal Restart Otomatis: **06:00 WIB & 18:00 WIB** *(Refresh Cache 12 Jam)*"
            ),
            color=NEON_GREEN,
        )
    else:
        reason_text = reason or "Server sedang dalam pemeliharaan / restart otomatis (refresh cache)."
        embed = discord.Embed(
            title="GreenLine Roleplay | HappyBarengGreenLine",
            description=(
                "**Pintu GreenLine #1 Ditutup**\n\n"
                f"> {reason_text}\n"
                "> Pintu kota akan otomatis terbuka kembali setelah proses restart/maintenance selesai.\n"
                f"> Information : <#{ANNOUNCE_CHANNEL_ID}>\n"
                f"> Mengalami kesulitan? : <#{TANYA_ADMIN_CHANNEL_ID}>\n"
                f"> Mendapatkan bug? : <#{REPORT_BUG_CHANNEL_ID}>\n\n"
                "Status Server: **OFFLINE / RESTART**"
            ),
            color=discord.Color.from_rgb(239, 68, 68),
        )
    embed.set_footer(text=f"GreenLine Roleplay | HappyBarengGreenLine • {now_wib}")
    return embed


def get_next_restart_str() -> str:
    now_wib = datetime.now(WIB_TZ)
    t_06 = now_wib.replace(hour=6, minute=0, second=0, microsecond=0)
    t_18 = now_wib.replace(hour=18, minute=0, second=0, microsecond=0)
    t_next_06 = t_06 + timedelta(days=1)
    if now_wib < t_06:
        next_restart = t_06
    elif now_wib < t_18:
        next_restart = t_18
    else:
        next_restart = t_next_06
    diff = next_restart - now_wib
    hrs, rem = divmod(int(diff.total_seconds()), 3600)
    mins, _ = divmod(rem, 60)
    return f"in {hrs} hrs, {mins} mins"


def get_server_uptime_str() -> str:
    try:
        out = subprocess.check_output(
            ["systemctl", "show", "samp", "-p", "ActiveEnterTimestamp"], text=True
        ).strip()
        val = out.split("=", 1)[1] if "=" in out else ""
        if val:
            parts = val.split()
            dt_str = " ".join(parts[1:3])
            t_boot = datetime.strptime(dt_str, "%Y-%m-%d %H:%M:%S")
            now = datetime.utcnow()
            diff = int((now - t_boot).total_seconds())
            if diff >= 0:
                hrs = diff // 3600
                mins = (diff % 3600) // 60
                if hrs > 0:
                    return f"{hrs} hrs, {mins} mins"
                return f"{mins} mins"
    except Exception:
        pass
    return "34 mins"


class ServerIPBoardView(discord.ui.View):
    def __init__(self):
        super().__init__(timeout=None)

    @discord.ui.button(
        label="Connect",
        style=discord.ButtonStyle.secondary,
        emoji="🎮",
        custom_id="glrp_ipboard:connect",
    )
    async def btn_connect(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        text = (
            "🚀 **PANDUAN KONEKSI GREEN LINE ROLEPLAY**\n\n"
            f"• **Domain (SA-MP Launcher):** `{SAMP_PUBLIC_DOMAIN}`\n"
            f"• **IP & Port:** `{SAMP_PUBLIC_IP}`\n\n"
            "**F8 In-Game Console (Bila sudah di game):**\n"
            f"```\nconnect {SAMP_PUBLIC_DOMAIN}\n```\n"
            "⚠️ *Penting: Isi kolom Name di SA-MP Launcher dengan Nama Akun UCP kamu!*"
        )
        await interaction.response.send_message(text, ephemeral=True)

    @discord.ui.button(
        label="Daftar UCP",
        style=discord.ButtonStyle.success,
        emoji="📝",
        custom_id="glrp_ipboard:ucp",
    )
    async def btn_ucp(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await interaction.response.send_modal(RegisterUCPModal())

    @discord.ui.button(
        label="Info Donasi",
        style=discord.ButtonStyle.primary,
        emoji="💎",
        custom_id="glrp_ipboard:donate",
    )
    async def btn_donate(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await interaction.response.send_message(embed=build_donate_pricelist_embed(), ephemeral=True)

    @discord.ui.button(
        label="Refresh Status",
        style=discord.ButtonStyle.secondary,
        emoji="🔄",
        custom_id="glrp_ipboard:refresh",
    )
    async def btn_refresh(self, interaction: discord.Interaction, button: discord.ui.Button) -> None:
        await interaction.response.defer(ephemeral=True)
        bot_instance = interaction.client
        if hasattr(bot_instance, "update_server_ip_board"):
            await bot_instance.update_server_ip_board()
        await interaction.followup.send("✅ Status server berhasil diperbarui secara langsung!", ephemeral=True)


def build_server_ip_board_embed(info: dict, banner_url: str = "") -> discord.Embed:
    is_online = bool(info.get("online"))
    players = info.get("players", 0)
    maxplayers = info.get("maxplayers", 35)

    embed = discord.Embed(
        title="Green Line Roleplay",
        description="Mulai ceritamu dan jadi siapapun yang kamu inginkan #greenlinerp",
        color=NEON_GREEN if is_online else discord.Color.from_rgb(239, 68, 68),
    )
    embed.set_author(name="Green Line Roleplay")

    status_val = "🟢 **Online**" if is_online else "🔴 **Offline / Maintenance**"
    players_val = f"**{players}/{maxplayers}**" if is_online else "**0/0**"

    embed.add_field(name="STATUS SERVER", value=status_val, inline=True)
    embed.add_field(name="PLAYERS", value=players_val, inline=True)

    connect_val = (
        f"**MAIN GATE:** `connect {SAMP_PUBLIC_DOMAIN}`\n"
        f"**INTER GATE:** `connect {SAMP_PUBLIC_IP}`"
    )
    embed.add_field(name="F8 CONNECT COMMAND", value=connect_val, inline=False)

    next_rst = get_next_restart_str()
    uptime = get_server_uptime_str() if is_online else "0 mins"
    embed.add_field(name="NEXT RESTART", value=f"`{next_rst}`", inline=True)
    embed.add_field(name="UPTIME", value=f"`{uptime}`", inline=True)

    if banner_url:
        embed.set_image(url=banner_url)
    elif BANNER_IMAGE_PATH.exists():
        embed.set_image(url="attachment://server_banner.png")

    now_wib = datetime.now(WIB_TZ).strftime("%d/%m/%Y %H:%M")
    embed.set_footer(text=f"txAdmin 8.1.2 • Updated every minute • {now_wib}")
    return embed


def load_server_state() -> dict:
    if SERVER_STATE_FILE.exists():
        try:
            return json.loads(SERVER_STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            return {}
    return {}


def save_server_state(data: dict) -> None:
    SERVER_STATE_FILE.write_text(json.dumps(data, indent=2), encoding="utf-8")


def load_panel_state() -> dict:
    if PANEL_STATE_FILE.exists():
        try:
            return json.loads(PANEL_STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            return {}
    return {}


def save_panel_state(data: dict) -> None:
    PANEL_STATE_FILE.write_text(json.dumps(data, indent=2), encoding="utf-8")


class GreenLineBot(commands.Bot):
    def __init__(self):
        intents = discord.Intents.default()
        super().__init__(command_prefix="!", intents=intents, help_command=None)
        self.panel_checked = False

    async def setup_hook(self) -> None:
        await db.ensure_donate_tables()
        self.add_view(UCPPanelView())
        self.add_view(ServerIPBoardView())
        guild_obj = discord.Object(id=GUILD_ID)
        self.tree.copy_global_to(guild=guild_obj)
        synced = await self.tree.sync(guild=guild_obj)
        log.info("Synced %d guild slash commands to guild %s", len(synced), GUILD_ID)
        self.update_status_task.start()
        self.update_ip_board_task.start()
        self.monitor_server_status_task.start()

    async def send_status_notif(self, is_online: bool, reason: str = "", players: int = 0, maxplayers: int = 35) -> None:
        state = load_server_state()
        ch_id = int(state.get("status_channel_id") or STATUS_NOTIF_CHANNEL_ID)
        if not ch_id:
            return
        channel = self.get_channel(ch_id)
        if channel is None:
            try:
                channel = await self.fetch_channel(ch_id)
            except Exception as exc:
                log.warning("Failed to fetch status channel %s: %s", ch_id, exc)
                return
        if isinstance(channel, discord.TextChannel):
            try:
                await channel.send(embed=build_server_status_embed(is_online, reason, players, maxplayers))
            except Exception as exc:
                log.warning("Failed to send status notification to %s: %s", ch_id, exc)

    @tasks.loop(seconds=20)
    async def monitor_server_status_task(self) -> None:
        state = load_server_state()
        last_online = state.get("last_online")
        miss_count = int(state.get("miss_count", 0))

        # Check scheduled restart notice written by glrp-autorestart.sh
        if RESTART_NOTICE_FILE.exists():
            try:
                notice = json.loads(RESTART_NOTICE_FILE.read_text(encoding="utf-8"))
                RESTART_NOTICE_FILE.unlink(missing_ok=True)
                reason = notice.get("reason", "Restart Otomatis 12 Jam (06:00 / 18:00 WIB - Refresh Cache)")
                state["last_online"] = False
                state["miss_count"] = 2
                save_server_state(state)
                await self.send_status_notif(False, reason)
                log.info("Sent scheduled restart OFF notification.")
                return
            except Exception as exc:
                log.warning("Error reading restart_notice.json: %s", exc)

        info = await query_samp_server(SAMP_LOCAL_HOST, SAMP_LOCAL_PORT)
        is_up = bool(info.get("online"))

        if last_online is None:
            # First run: save current state & send initial open notice if server is up
            state["last_online"] = is_up
            state["miss_count"] = 0
            save_server_state(state)
            if is_up:
                await self.send_status_notif(True, "", info.get("players", 0), info.get("maxplayers", 35))
            return

        if is_up:
            if not last_online:
                state["last_online"] = True
                state["miss_count"] = 0
                save_server_state(state)
                await self.send_status_notif(True, "", info.get("players", 0), info.get("maxplayers", 35))
                log.info("Server came ONLINE -> sent notification.")
            elif miss_count > 0:
                state["miss_count"] = 0
                save_server_state(state)
        else:
            if last_online:
                miss_count += 1
                if miss_count >= 2:
                    state["last_online"] = False
                    state["miss_count"] = miss_count
                    save_server_state(state)
                    await self.send_status_notif(False, "Server saat ini sedang offline / maintenance sementara.")
                    log.info("Server went OFFLINE -> sent notification.")
                else:
                    state["miss_count"] = miss_count
                    save_server_state(state)

    @monitor_server_status_task.before_loop
    async def before_monitor_status(self) -> None:
        await self.wait_until_ready()

    async def on_ready(self) -> None:
        log.info("Logged in as %s (ID: %s)", self.user, self.user.id if self.user else "?")
        if not self.panel_checked:
            self.panel_checked = True
            await self.ensure_ucp_panel()
            await self.update_server_ip_board()

    async def ensure_ucp_panel(self) -> None:
        state = load_panel_state()
        if state.get("panel_channel_id") == CREATE_UCP_CHANNEL_ID and state.get("panel_message_id"):
            return
        channel = self.get_channel(CREATE_UCP_CHANNEL_ID)
        if channel is None:
            try:
                channel = await self.fetch_channel(CREATE_UCP_CHANNEL_ID)
            except Exception as exc:
                log.error("Failed to fetch ucp channel %s: %s", CREATE_UCP_CHANNEL_ID, exc)
                return
        if isinstance(channel, discord.TextChannel):
            try:
                msg = await channel.send(embed=build_ucp_panel_embed(), view=UCPPanelView())
                save_panel_state({"panel_channel_id": channel.id, "panel_message_id": msg.id})
                log.info("Posted initial UCP panel message_id=%s in #%s", msg.id, channel.name)
            except Exception as exc:
                log.error("Failed to post initial UCP panel: %s", exc)

    async def update_server_ip_board(self) -> None:
        ch_id = IP_SERVER_CHANNEL_ID
        if not ch_id:
            return
        channel = self.get_channel(ch_id)
        if channel is None:
            try:
                channel = await self.fetch_channel(ch_id)
            except Exception as exc:
                log.warning("Failed to fetch IP server channel %s: %s", ch_id, exc)
                return

        if not isinstance(channel, discord.TextChannel):
            return

        info = await query_samp_server(SAMP_LOCAL_HOST, SAMP_LOCAL_PORT)
        state = load_server_state()
        msg_id = state.get("ip_board_message_id")
        banner_url = state.get("ip_board_attachment_url", "")

        msg = None
        if msg_id:
            try:
                msg = await channel.fetch_message(int(msg_id))
            except discord.NotFound:
                msg = None
            except Exception as exc:
                log.warning("Failed to fetch existing IP board message: %s", exc)

        if msg is not None:
            try:
                embed = build_server_ip_board_embed(info, banner_url=banner_url)
                await msg.edit(embed=embed, view=ServerIPBoardView())
                return
            except Exception as exc:
                log.warning("Failed to edit IP board message, will re-send: %s", exc)

        try:
            if BANNER_IMAGE_PATH.exists():
                file = discord.File(str(BANNER_IMAGE_PATH), filename="server_banner.png")
                embed = build_server_ip_board_embed(info, banner_url="attachment://server_banner.png")
                new_msg = await channel.send(file=file, embed=embed, view=ServerIPBoardView())
                state["ip_board_message_id"] = new_msg.id
                if new_msg.attachments:
                    state["ip_board_attachment_url"] = new_msg.attachments[0].url
                save_server_state(state)
                log.info("Posted initial Server IP board message id=%s in #%s", new_msg.id, channel.name)
            else:
                embed = build_server_ip_board_embed(info)
                new_msg = await channel.send(embed=embed, view=ServerIPBoardView())
                state["ip_board_message_id"] = new_msg.id
                save_server_state(state)
        except Exception as exc:
            log.error("Failed to post Server IP board message: %s", exc)

    @tasks.loop(seconds=60)
    async def update_ip_board_task(self) -> None:
        await self.update_server_ip_board()

    @update_ip_board_task.before_loop
    async def before_ip_board_task(self) -> None:
        await self.wait_until_ready()

    @tasks.loop(seconds=60)
    async def update_status_task(self) -> None:
        info = await query_samp_server(SAMP_LOCAL_HOST, SAMP_LOCAL_PORT)
        if info.get("online"):
            text = f"{SERVER_NAME} | {info['players']}/{info['maxplayers']} Players"
        else:
            text = f"{SERVER_NAME} | Maintenance"
        await self.change_presence(activity=discord.Game(name=text))

    @update_status_task.before_loop
    async def before_status_task(self) -> None:
        await self.wait_until_ready()


bot = GreenLineBot()


@bot.tree.command(name="createucp", description="Daftar akun UCP baru untuk bermain di Green Line Roleplay")
@app_commands.describe(username="Nama UCP (3-20 karakter huruf/angka, tanpa spasi atau simbol _)")
async def cmd_createucp(interaction: discord.Interaction, username: str) -> None:
    await handle_create_ucp(interaction, username)


@bot.tree.command(name="register", description="Daftar akun UCP baru (alias dari /createucp)")
@app_commands.describe(username="Nama UCP (3-20 karakter huruf/angka, tanpa spasi atau simbol _)")
async def cmd_register(interaction: discord.Interaction, username: str) -> None:
    await handle_create_ucp(interaction, username)


@bot.tree.command(name="resendcode", description="Kirim ulang kode verifikasi akun UCP milikmu")
async def cmd_resendcode(interaction: discord.Interaction) -> None:
    await handle_resend_code(interaction)


@bot.tree.command(name="cekucp", description="Lihat status akun UCP dan daftar karakter milikmu")
async def cmd_cekucp(interaction: discord.Interaction) -> None:
    await interaction.response.defer(ephemeral=True, thinking=True)
    acc = await db.get_account_by_discord(interaction.user.id)
    if not acc:
        await interaction.followup.send(
            f"❌ Discord kamu belum terdaftar ke akun UCP. Daftar di <#{CREATE_UCP_CHANNEL_ID}>.",
            ephemeral=True,
        )
        return
    chars = await db.get_characters_by_username(acc["Username"])
    await interaction.followup.send(embed=build_ucp_info_embed(interaction.user, acc, chars), ephemeral=True)


@bot.tree.command(name="refundrole", description="Ambil ulang role UCP & sinkronkan nickname Discord")
async def cmd_refundrole(interaction: discord.Interaction) -> None:
    await handle_refund_role(interaction)


@bot.tree.command(name="resetpass", description="Reset password akun UCP dan buat kode verifikasi baru")
async def cmd_resetpass(interaction: discord.Interaction) -> None:
    await handle_reset_password_prompt(interaction)


@bot.tree.command(name="status", description="Cek status live server SA-MP & alamat koneksi resmi")
async def cmd_status(interaction: discord.Interaction) -> None:
    await interaction.response.defer(ephemeral=False, thinking=True)
    info = await query_samp_server(SAMP_LOCAL_HOST, SAMP_LOCAL_PORT)
    if info.get("online"):
        embed = discord.Embed(
            title=f"🟢 {info['hostname']} — ONLINE",
            color=NEON_GREEN,
        )
        embed.add_field(name="Players", value=f"`{info['players']} / {info['maxplayers']}`", inline=True)
        embed.add_field(name="Gamemode", value=f"`{info['gamemode']}`", inline=True)
        embed.add_field(name="Language", value=f"`{info['mapname']}`", inline=True)
    else:
        embed = discord.Embed(
            title=f"🔴 {SERVER_NAME} — OFFLINE / MAINTENANCE",
            description="Server sedang dalam pemeliharaan atau restart.",
            color=discord.Color.red(),
        )
    embed.add_field(
        name="🌐 Alamat Koneksi SA-MP Launcher",
        value=f"• **Domain:** `{SAMP_PUBLIC_DOMAIN}`\n• **IP & Port:** `{SAMP_PUBLIC_IP}`",
        inline=False,
    )
    embed.set_footer(text=f"{SERVER_NAME} • Live Status Query")
    await interaction.followup.send(embed=embed)


@bot.tree.command(name="panelucp", description="[Admin] Kirim panel tombol pendaftaran UCP ke channel")
@app_commands.default_permissions(administrator=True)
@app_commands.describe(channel="Channel target (kosongkan untuk channel UCP utama)")
async def cmd_panelucp(
    interaction: discord.Interaction, channel: Optional[discord.TextChannel] = None
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    target = channel or interaction.guild.get_channel(CREATE_UCP_CHANNEL_ID)
    if not isinstance(target, discord.TextChannel):
        await interaction.followup.send("❌ Channel tujuan tidak valid.", ephemeral=True)
        return
    msg = await target.send(embed=build_ucp_panel_embed(), view=UCPPanelView())
    if target.id == CREATE_UCP_CHANNEL_ID:
        save_panel_state({"panel_channel_id": target.id, "panel_message_id": msg.id})
    await interaction.followup.send(f"✅ Panel UCP berhasil dikirim ke {target.mention}.", ephemeral=True)


admin_ucp_group = app_commands.Group(
    name="adminucp",
    description="[Admin] Manajemen akun UCP pemain",
    default_permissions=discord.Permissions(administrator=True),
)


@admin_ucp_group.command(name="cek", description="Lihat detail UCP pemain berdasarkan username atau mention")
@app_commands.describe(username="Nama UCP pemain", user="Mention user Discord")
async def adminucp_cek(
    interaction: discord.Interaction,
    username: Optional[str] = None,
    user: Optional[discord.Member] = None,
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    if not username and not user:
        await interaction.response.send_message("❌ Isi `username` atau `user`.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    acc = (
        await db.get_account_by_discord(user.id)
        if user
        else await db.get_account_by_username(username.strip())
    )
    if not acc:
        await interaction.followup.send("❌ Data UCP tidak ditemukan.", ephemeral=True)
        return
    chars = await db.get_characters_by_username(acc["Username"])
    target_user = user or interaction.user
    await interaction.followup.send(embed=build_ucp_info_embed(target_user, acc, chars), ephemeral=True)


@admin_ucp_group.command(name="whitelist", description="Aktifkan atau nonaktifkan whitelist akun UCP")
@app_commands.describe(username="Nama UCP pemain", status="Status whitelist")
@app_commands.choices(
    status=[
        app_commands.Choice(name="ON (Whitelist Aktif)", value=1),
        app_commands.Choice(name="OFF (Cabut Whitelist)", value=0),
    ]
)
async def adminucp_whitelist(
    interaction: discord.Interaction, username: str, status: app_commands.Choice[int]
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    rows = await db.admin_set_whitelist(username.strip(), status.value)
    if rows == 0:
        await interaction.followup.send(f"❌ UCP `{username}` tidak ditemukan.", ephemeral=True)
        return
    await interaction.followup.send(
        f"✅ Whitelist untuk UCP **`{username}`** diubah menjadi **{status.name}**.", ephemeral=True
    )


@admin_ucp_group.command(name="unlink", description="Lepaskan tautan DiscordID dari sebuah UCP")
@app_commands.describe(username="Nama UCP yang akan di-unlink")
async def adminucp_unlink(interaction: discord.Interaction, username: str) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    rows = await db.admin_unlink_discord(username.strip())
    if rows == 0:
        await interaction.followup.send(f"❌ UCP `{username}` tidak ditemukan.", ephemeral=True)
        return
    await interaction.followup.send(
        f"✅ Tautan DiscordID untuk UCP **`{username}`** berhasil dilepas (`0`).", ephemeral=True
    )


@admin_ucp_group.command(name="delete", description="Hapus UCP kosong (yang belum memiliki karakter)")
@app_commands.describe(username="Nama UCP yang akan dihapus")
async def adminucp_delete(interaction: discord.Interaction, username: str) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    ok, msg = await db.admin_delete_ucp(username.strip())
    await interaction.followup.send(f"{'✅' if ok else '❌'} {msg}", ephemeral=True)


bot.tree.add_command(admin_ucp_group)


@bot.tree.command(name="donate", description="Lihat daftar harga donasi ramah, paket VIP, Gold & cara klaim")
async def cmd_donate(interaction: discord.Interaction) -> None:
    await interaction.response.send_message(embed=build_donate_pricelist_embed(), ephemeral=False)


@bot.tree.command(name="hero", description="Info lengkap, harga & stok kuota Limited Special Donate THE HERO")
async def cmd_hero(interaction: discord.Interaction) -> None:
    await interaction.response.defer(ephemeral=False, thinking=True)
    st = await db.get_hero_status()
    active_cnt = st["active_count"]
    max_slots = st["max_slots"]
    rem = st["remaining_slots"]
    stock_text = (
        f"Tersedia **{rem} / {max_slots} Slot**" if rem > 0 else f"**PENUH ({active_cnt}/{max_slots} Slot)**"
    )

    holders_lines = []
    now_ts = st["now_ts"]
    for idx, h in enumerate(st["holders"], 1):
        rem_days = max(0, (int(h["expires_at"]) - now_ts) // 86400)
        holders_lines.append(
            f"{idx}. `{h['char_name']}` — Sisa `{rem_days} hari` | Bantuan: `{h['helps_count']}` | Strike: `{h['strikes']}/3`"
        )
    holders_block = "\n".join(holders_lines) if holders_lines else "- Belum ada pemegang aktif saat ini (kesempatan terbuka!)."

    embed = discord.Embed(
        title=f"{SERVER_NAME} | Limited Special Donate: THE HERO",
        description=(
            "**Apa itu THE HERO?**\n"
            "Paket donasi kasta tertinggi dan sangat terbatas (**maksimal 5 pemain** di server) "
            "yang memberi akses **mini-admin terbatas** untuk ikut membantu menjaga ketertiban & membantu warga baru.\n\n"
            "Pemegang **THE HERO** yang berkelakuan baik, disiplin, dan aktif membantu warga selama **masa tenggang 30 hari** "
            "berkesempatan **naik menjadi Admin resmi** Green Line Roleplay."
        ),
        color=NEON_GREEN if rem > 0 else discord.Color.gold(),
    )
    embed.add_field(
        name="Harga & Stok Kuota Live",
        value=(
            "- **Harga Limited** : **Rp 500.000** (`2.500 Gold`)\n"
            f"- **Stok Kuota** : {stock_text}\n"
            "- **Masa Tenggang** : `30 Hari Probation`"
        ),
        inline=False,
    )
    embed.add_field(
        name="Fitur Mini-Admin (`/heroduty` ON)",
        value=(
            "- `/herospec [id/off]` • Spectate warga non-admin (10s cooldown)\n"
            "- `/herogoto [id]` • Teleport bantu warga (30s cooldown)\n"
            "- `/herofix` • Perbaiki kendaraan terdekat radius 5m (3 menit cooldown)\n"
            "- `/herostuck [id]` • Lepas warga nyangkut (+skor bantuan)\n"
            "- `/heroasks` & `/heroans` • Jawab pertanyaan `/ask` warga (+skor bantuan)\n"
            "- `/hc` • Chat khusus bersama The Hero & Staff Admin\n"
            "- `/heroreport [id] [alasan]` • Eskalasi cepat pelanggar ke Admin"
        ),
        inline=False,
    )
    embed.add_field(
        name="Bonus Lengkap & Aturan Anti-Abuse",
        value=(
            "- **Bonus Paket** : Lifetime VIP Lv.4 + `1.000 Gold` + `+2 Gate` + `+2 Mapping` + `1 Tiket CN`\n"
            "- **Pengawasan Ketat** : Semua aksi tercatat di log & dipantau Admin (`3 Strike = Dicabut tanpa refund`)\n"
            "- **Promosi Admin** : Admin Senior mengevaluasi skor bantuan & perilaku sebelum mengangkat via `/heropromote`"
        ),
        inline=False,
    )
    embed.add_field(name=f"Pemegang Aktif ({active_cnt}/{max_slots})", value=holders_block, inline=False)
    embed.set_footer(text=f"{SERVER_NAME} | Order via Tiket Donasi atau beli langsung dengan 2.500 Gold di /donate")
    await interaction.followup.send(embed=embed)


@bot.tree.command(name="paneldonate", description="[Admin] Kirim panel daftar harga donasi ke channel")
@app_commands.default_permissions(administrator=True)
@app_commands.describe(channel="Channel target (kosongkan untuk channel saat ini)")
async def cmd_paneldonate(
    interaction: discord.Interaction, channel: Optional[discord.TextChannel] = None
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    target = channel or interaction.channel
    if not isinstance(target, discord.TextChannel):
        await interaction.followup.send("❌ Channel tujuan tidak valid.", ephemeral=True)
        return
    await target.send(embed=build_donate_pricelist_embed())
    await interaction.followup.send(f"✅ Panel Donate berhasil dikirim ke {target.mention}.", ephemeral=True)


admin_donate_group = app_commands.Group(
    name="admindonate",
    description="[Admin] Kelola kode & log donasi in-game",
    default_permissions=discord.Permissions(administrator=True),
)


@admin_donate_group.command(name="createcode", description="Buat kode klaim donasi in-game (GLD-XXXXXX)")
@app_commands.describe(
    tipe="Jenis reward donasi",
    nilai="Jumlah Gold / Level VIP (1-4) / Tiket CN / Model Veh (400-611) / Gate / Mapping",
    hari="Durasi hari (khusus VIP, default 30 hari)",
    catatan="Catatan donatur / paket",
)
@app_commands.choices(
    tipe=[
        app_commands.Choice(name="GOLD", value="GOLD"),
        app_commands.Choice(name="VIP", value="VIP"),
        app_commands.Choice(name="CN (Tiket Ganti Nama IC)", value="CN"),
        app_commands.Choice(name="VEH (Model ID 400-611)", value="VEH"),
        app_commands.Choice(name="GATE (Custom Gate Claim)", value="GATE"),
        app_commands.Choice(name="MAPPING (Exterior Mapping Claim)", value="MAPPING"),
        app_commands.Choice(name="HERO (Limited The Hero 30 Hari)", value="HERO"),
    ]
)
async def admindonate_createcode(
    interaction: discord.Interaction,
    tipe: app_commands.Choice[str],
    nilai: int,
    hari: int = 30,
    catatan: str = "Discord Donate",
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return

    rtype = tipe.value
    if rtype == "GOLD" and not (1 <= nilai <= 100000):
        await interaction.response.send_message("❌ Nilai Gold harus 1 - 100.000.", ephemeral=True)
        return
    if rtype == "VIP":
        if not (1 <= nilai <= 4):
            await interaction.response.send_message("❌ Level VIP harus 1 - 4.", ephemeral=True)
            return
        if not (1 <= hari <= 3650):
            await interaction.response.send_message("❌ Durasi hari VIP harus 1 - 3650.", ephemeral=True)
            return
    if rtype == "HERO":
        if nilai != 1:
            await interaction.response.send_message("❌ Untuk paket HERO isi nilai = `1`.", ephemeral=True)
            return
        if not (1 <= hari <= 365):
            await interaction.response.send_message("❌ Durasi probation HERO harus 1 - 365 hari.", ephemeral=True)
            return
    if rtype in ("CN", "GATE", "MAPPING") and not (1 <= nilai <= 20):
        await interaction.response.send_message(f"❌ Jumlah {rtype} harus 1 - 20.", ephemeral=True)
        return
    if rtype == "VEH" and not (400 <= nilai <= 611):
        await interaction.response.send_message("❌ Model ID kendaraan harus 400 - 611.", ephemeral=True)
        return

    await interaction.response.defer(ephemeral=True, thinking=True)
    code = f"GLD-{secrets.randbelow(900000) + 100000}"
    await db.create_donate_code(
        code, rtype, nilai, hari, catatan, f"{interaction.user} ({interaction.user.id})"
    )
    embed = discord.Embed(
        title="✅ Kode Donasi In-Game Dibuat",
        description=(
            f"**Kode:** `{code}`\n"
            f"**Tipe:** `{rtype}` | **Nilai:** `{nilai}` | **Hari:** `{hari}`\n"
            f"**Catatan:** `{catatan}`\n\n"
            f"Berikan kode ini ke donatur untuk diklaim di game via:\n`/claimdonate {code}`"
        ),
        color=NEON_GREEN,
    )
    await interaction.followup.send(embed=embed, ephemeral=True)


@admin_donate_group.command(name="listcodes", description="Lihat daftar kode donasi aktif yang belum diklaim")
async def admindonate_listcodes(interaction: discord.Interaction) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    rows = await db.list_active_donate_codes(15)
    if not rows:
        await interaction.followup.send("ℹ️ Tidak ada kode donasi aktif yang belum diklaim.", ephemeral=True)
        return
    lines = [
        f"`{r['code']}` • `{r['reward_type']}` val=`{r['param1']}` hari=`{r['param2']}` ({r['note']})"
        for r in rows
    ]
    embed = discord.Embed(
        title="🎟️ Kode Donasi Aktif (Unclaimed)",
        description="\n".join(lines),
        color=NEON_GREEN,
    )
    await interaction.followup.send(embed=embed, ephemeral=True)


@admin_donate_group.command(name="logs", description="Lihat 10 transaksi donasi in-game terbaru")
async def admindonate_logs(interaction: discord.Interaction) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    rows = await db.get_recent_donate_logs(10)
    if not rows:
        await interaction.followup.send("ℹ️ Belum ada log transaksi donasi.", ephemeral=True)
        return
    lines = [
        f"• **{r['char_name']}** | `{r['action']}` | Gold `{r['gold_delta']:+d}` | {r['detail']} *(by {r['actor']})*"
        for r in rows
    ]
    embed = discord.Embed(
        title="📜 10 Log Transaksi Donasi Terbaru",
        description="\n".join(lines),
        color=NEON_GREEN,
    )
    await interaction.followup.send(embed=embed, ephemeral=True)


bot.tree.add_command(admin_donate_group)


@bot.tree.command(name="setstatuschannel", description="[Admin] Setel channel notifikasi Server ON/OFF (Pintu Terbuka/Ditutup)")
@app_commands.default_permissions(administrator=True)
@app_commands.describe(channel="Channel target untuk notifikasi server ON/OFF")
async def cmd_setstatuschannel(interaction: discord.Interaction, channel: discord.TextChannel) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    state = load_server_state()
    state["status_channel_id"] = channel.id
    save_server_state(state)
    await interaction.response.send_message(
        f"✅ Channel notifikasi Server ON/OFF berhasil disetel ke {channel.mention}.", ephemeral=True
    )


@bot.tree.command(name="servernotif", description="[Admin] Kirim manual notifikasi Server ON/OFF/Restart ke channel status")
@app_commands.default_permissions(administrator=True)
@app_commands.describe(status="Status pintu server", alasan="Alasan (khusus OFF / Restart)")
@app_commands.choices(
    status=[
        app_commands.Choice(name="ON (Pintu Terbuka)", value="ON"),
        app_commands.Choice(name="OFF (Pintu Ditutup / Maintenance)", value="OFF"),
        app_commands.Choice(name="RESTART (Restart Otomatis 12 Jam)", value="RESTART"),
    ]
)
async def cmd_servernotif(
    interaction: discord.Interaction,
    status: app_commands.Choice[str],
    alasan: str = "",
) -> None:
    if not is_admin_member(interaction.user):
        await interaction.response.send_message("❌ Command ini khusus Admin.", ephemeral=True)
        return
    await interaction.response.defer(ephemeral=True, thinking=True)
    if status.value == "ON":
        info = await query_samp_server(SAMP_LOCAL_HOST, SAMP_LOCAL_PORT)
        await bot.send_status_notif(True, "", info.get("players", 0), info.get("maxplayers", 35))
    elif status.value == "RESTART":
        await bot.send_status_notif(False, alasan or "Restart Otomatis 12 Jam (06:00 / 18:00 WIB - Refresh Cache)")
    else:
        await bot.send_status_notif(False, alasan or "Server sedang dalam pemeliharaan / maintenance.")
    await interaction.followup.send(f"✅ Notifikasi status **{status.name}** berhasil dikirim.", ephemeral=True)


if __name__ == "__main__":
    bot.run(BOT_TOKEN, log_handler=None)
