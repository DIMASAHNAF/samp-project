#include <YSI/y_hooks>

static gGate_PromptID[MAX_PLAYERS] = {-1, ...};

stock Gate_PromptPassword(playerid, gate_id)
{
	gGate_PromptID[playerid] = gate_id;
	Dialog_Show(playerid, PasswordedGate, DIALOG_STYLE_INPUT,
		sprintf("Gate #%d - Kode Akses", gate_id),
		WHITE"Gate ini dilindungi kode akses.\nMasukkan kode gate:",
		"Buka/Tutup", "Batal");
	return 1;
}

hook OnPlayerConnect(playerid)
{
	editGateID[playerid] = -1;
	editGateMode[playerid] = 0;
	gGate_PromptID[playerid] = -1;
	return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
	editGateID[playerid] = -1;
	editGateMode[playerid] = 0;
	gGate_PromptID[playerid] = -1;
	return 1;
}

hook OnPlayerKeyStateChange(playerid, newkeys, oldkeys)
{
	if(((GetPlayerState(playerid) == PLAYER_STATE_DRIVER) && (newkeys & KEY_CROUCH)) || ((GetPlayerState(playerid) == PLAYER_STATE_ONFOOT) && (newkeys & KEY_CTRL_BACK)))
	{
		new gate_id = Gate_Nearest(playerid);

		if(gate_id != -1) {
			new houseid = GetHouseByID(Gate_House(gate_id));

			if ((Gate_Faction(gate_id) != -1) && GetPlayerFactionID(playerid) != Gate_Faction(gate_id))
				return 0;

			if ((Gate_Workshop(gate_id) != -1) && !Workshop_IsOwner(playerid, Gate_Workshop(gate_id)) && !Workshop_Employe(playerid, Gate_Workshop(gate_id)))
				return 0;

			if ((houseid != -1) && !House_IsOwner(playerid, houseid))
				return 0;

			if(!strcmp(GateData[gate_id][gatePassword], "none", true) || isnull(GateData[gate_id][gatePassword])) Gate_Operate(gate_id);
			else Gate_PromptPassword(playerid, gate_id);
		}
	}
	return 1;
}

hook OnPlayerEditDynObj(playerid, objectid, response, Float:x, Float:y, Float:z, Float:rx, Float:ry, Float:rz)
{
	if (editGateID[playerid] != -1)
	{
		new gate_id = editGateID[playerid];
		if(response == EDIT_RESPONSE_CANCEL)
		{
			Gate_Sync(gate_id);
			editGateID[playerid] = -1;
			editGateMode[playerid] = 0;
			SendServerMessage(playerid, "Edit posisi gate dibatalkan.");
		}
		else if(response == EDIT_RESPONSE_FINAL)
		{
			new edit_mode = editGateMode[playerid];
			if(edit_mode == EDIT_GATE_POS) {
				Gate_SetObjectPos(gate_id, x, y, z, rx, ry, rz);
				Gate_Sync(gate_id);
				Gate_Save(gate_id, SAVE_GATE_POS);
				SendServerMessage(playerid, "Posisi TERTUTUP Gate #%d berhasil diperbarui.", gate_id);
			}
			if(edit_mode == EDIT_GATE_MOVE) {
				Gate_SetObjectMove(gate_id, x, y, z, rx, ry, rz);
				Gate_Sync(gate_id);
				Gate_Save(gate_id, SAVE_GATE_MOVE);
				SendServerMessage(playerid, "Posisi TERBUKA Gate #%d berhasil diperbarui.", gate_id);
			}
			editGateID[playerid] = -1;
			editGateMode[playerid] = 0;
		}
	}
	return 1;
}

Dialog:PasswordedGate(playerid, response, listitem, inputtext[])
{
	new gate_id = gGate_PromptID[playerid];
	gGate_PromptID[playerid] = -1;

	if (!response) return 1;
	if (!Gate_Exists(gate_id))
		return SendErrorMessage(playerid, "Gate tidak ditemukan.");

	if (!IsPlayerInRangeOfPoint(playerid, float(GateData[gate_id][gateRadius]) + 3.0,
		GateData[gate_id][gatePosition][0], GateData[gate_id][gatePosition][1], GateData[gate_id][gatePosition][2]))
		return SendErrorMessage(playerid, "Kamu terlalu jauh dari gate tersebut!");

	if (isnull(inputtext) || strlen(inputtext) > 22)
		return Gate_PromptPassword(playerid, gate_id);

	if (!strcmp(inputtext, GateData[gate_id][gatePassword], false)) {
		Gate_Operate(gate_id);
	} else {
		SendErrorMessage(playerid, "Kode gate salah!");
		Gate_PromptPassword(playerid, gate_id);
	}
	return 1;
}
