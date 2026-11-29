#include <YSI/y_hooks>

static gGate_EditTarget[MAX_PLAYERS] = {-1, ...};

hook OnPlayerConnect(playerid)
{
	gGate_EditTarget[playerid] = -1;
	return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
	gGate_EditTarget[playerid] = -1;
	return 1;
}

static GLGate_OpenEditDialog(playerid, gate_id)
{
	if (!Gate_Exists(gate_id))
		return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

	gGate_EditTarget[playerid] = gate_id;
	new body[512], pwDisplay[32];
	if (!strcmp(GateData[gate_id][gatePassword], "none", true))
		format(pwDisplay, sizeof(pwDisplay), "{94A3B8}Tanpa Kode");
	else
		format(pwDisplay, sizeof(pwDisplay), "%s", GateData[gate_id][gatePassword]);

	format(body, sizeof(body),
		"Pengaturan Gate #%d\tNilai Saat Ini\n\
		{39FF14}Edit Posisi Tertutup (3D Editor)\t%.1f, %.1f, %.1f\n\
		{39FF14}Edit Posisi Terbuka / Move (3D Editor)\t%.1f, %.1f, %.1f\n\
		{FFFFFF}Atur / Hapus Kode PIN Gate\t%s\n\
		{FFFFFF}Ubah Model Object Gate\tModel %d\n\
		{FFFFFF}Ubah Kecepatan & Radius\t%.1f / %d m\n\
		{FFFFFF}Atur Kunci Akses (Faction / House / WS)\tFac:%d House:%d WS:%d\n\
		{39FF14}Tes Buka / Tutup Gate Sekarang\t%s\n\
		{EF4444}Hapus Gate Ini Secara Permanen\tDELETE",
		gate_id,
		GateData[gate_id][gatePosition][0], GateData[gate_id][gatePosition][1], GateData[gate_id][gatePosition][2],
		GateData[gate_id][gateMovePosition][0], GateData[gate_id][gateMovePosition][1], GateData[gate_id][gateMovePosition][2],
		pwDisplay,
		GateData[gate_id][gateModel],
		GateData[gate_id][gateSpeed], GateData[gate_id][gateRadius],
		GateData[gate_id][gateFaction], GateData[gate_id][gateHouse], GateData[gate_id][gateWorkshop],
		(GateData[gate_id][gateStatus] == GATE_OPEN) ? "TERBUKA" : "TERTUTUP"
	);
	Dialog_Show(playerid, GLGate_EditMenu, DIALOG_STYLE_TABLIST_HEADERS,
		sprintf("Green Line | Edit Gate #%d", gate_id), body, "Pilih", "Tutup");
	return 1;
}

SSCANF:GateMenu(string[])
{
	if(!strcmp(string,"create",true)) return 1;
	else if(!strcmp(string,"delete",true)) return 2;
	else if(!strcmp(string,"pos",true)) return 3;
	else if(!strcmp(string,"move",true)) return 4;
	else if(!strcmp(string,"password",true)) return 5;
	else if(!strcmp(string,"radius",true)) return 6;
	else if(!strcmp(string,"faction",true)) return 7;
	else if(!strcmp(string,"linkid",true)) return 8;
	else if(!strcmp(string,"removelinkid",true)) return 9;
	else if(!strcmp(string,"speed",true)) return 10;
	else if(!strcmp(string,"workshop",true)) return 11;
	else if(!strcmp(string,"vw",true)) return 12;
	else if(!strcmp(string,"int",true)) return 13;
	else if(!strcmp(string,"house",true)) return 14;
	else if(!strcmp(string,"model",true)) return 15;
	return 0;
}

CMD:gatemenu(playerid, params[])
{
	if (CheckAdmin(playerid, 6))
		return PermissionError(playerid);

	new gate_id, action, nextParams[128];
	if(sscanf(params, "k<GateMenu>S()[128]", action, nextParams))
		return SendSyntaxMessage(playerid, "/gatemenu [create/delete/pos/move/password/radius/faction/linkid/removelinkid/speed/workshop/vw/int/house/model]");

	switch(action)
	{
		case 1: // Create
		{
			new modelId;
			if(sscanf(nextParams, "d", modelId))
				return SendSyntaxMessage(playerid, "/gatemenu create <model id>");

			if (modelId < 300 || modelId > 20000)
				return SendErrorMessage(playerid, "Model ID object tidak valid (300 - 20000).");

			new Float:x, Float:y, Float:z, Float:angle, vw, interior;
			GetPlayerPos(playerid, x, y, z);
			GetPlayerFacingAngle(playerid, angle);
			GetXYInFrontOfPlayer(playerid, x, y, 3.0);
			vw = GetPlayerVirtualWorld(playerid);
			interior = GetPlayerInterior(playerid);

			if((gate_id = Gate_Create(modelId, x, y, z, 0.0, 0.0, angle, vw, interior)) != INVALID_ITERATOR_SLOT) {
				SendServerMessage(playerid, "Sukses membuat gate object (Model: %d, ID: %d). Gunakan /editgate %d atau atur posisi.", modelId, gate_id, gate_id);
				return GLGate_OpenEditDialog(playerid, gate_id);
			}
			SendErrorMessage(playerid, "Slot gate sudah mencapai batas maksimal (%d gate).", MAX_DYNAMIC_GATE);
		}
		case 2: // Delete
		{
			new last_gate_id;
			if(sscanf(nextParams, "d", gate_id))
				return SendSyntaxMessage(playerid, "/gatemenu delete <gate id>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			last_gate_id = GateData[gate_id][gateID];
			if(Gate_Delete(gate_id)) {
				foreach(new i : Gates) if(GateData[i][gateLinkID] == last_gate_id) {
					GateData[i][gateLinkID] = -1;
					Gate_Save(i, SAVE_GATE_LINKID);
					break;
				}
				SendServerMessage(playerid, "Gate ID %d telah dihapus dari server.", gate_id);
			} else SendErrorMessage(playerid, "Gagal menghapus gate ID %d.", gate_id);
		}
		case 3: // Position
		{
			if(sscanf(nextParams, "d", gate_id))
				return SendSyntaxMessage(playerid, "/gatemenu pos <gate id>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			editGateID[playerid] = gate_id;
			editGateMode[playerid] = EDIT_GATE_POS;
			EditDynamicObject(playerid, Gate_ObjectID(gate_id));
		}
		case 4: // Move
		{
			if(sscanf(nextParams, "d", gate_id))
				return SendSyntaxMessage(playerid, "/gatemenu move <gate id>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			editGateID[playerid] = gate_id;
			editGateMode[playerid] = EDIT_GATE_MOVE;
			EditDynamicObject(playerid, Gate_ObjectID(gate_id));
		}
		case 5: // Password
		{
			new gate_password[24];
			if(sscanf(nextParams, "ds[24]", gate_id, gate_password))
				return SendSyntaxMessage(playerid, "/gatemenu password <gate id> <kode ('none' untuk hapus)>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			format(GateData[gate_id][gatePassword], 24, "%s", gate_password);
			Gate_Save(gate_id, SAVE_GATE_PASSWORD);
			SendServerMessage(playerid, "Password gate #%d diubah menjadi: {39FF14}%s", gate_id, gate_password);
		}
		case 6: // Radius
		{
			new gate_radius;
			if(sscanf(nextParams, "dd", gate_id, gate_radius))
				return SendSyntaxMessage(playerid, "/gatemenu radius <gate id> <radius 3 - 15>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if(gate_radius < 3 || gate_radius > 15)
				return SendErrorMessage(playerid, "Radius dibatasi antara 3 - 15 meter.");

			GateData[gate_id][gateRadius] = gate_radius;
			Gate_Save(gate_id, SAVE_GATE_RADIUS);
			SendServerMessage(playerid, "Radius gate #%d diubah menjadi %d meter.", gate_id, gate_radius);
		}
		case 7: // Faction
		{
			new gate_faction;
			if(sscanf(nextParams, "dd", gate_id, gate_faction))
				return SendSyntaxMessage(playerid, "/gatemenu faction <gate id> <faction id (-1 disable)>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if((gate_faction < -1 || gate_faction >= MAX_FACTIONS) || (gate_faction != -1 && !FactionData[gate_faction][factionExists]))
				return SendErrorMessage(playerid, "Faction ID tidak terdaftar.");

			GateData[gate_id][gateFaction] = (gate_faction == -1) ? (-1) : (FactionData[gate_faction][factionID]);
			Gate_Save(gate_id, SAVE_GATE_FACTION);
			SendServerMessage(playerid, "Gate #%d disetel ke faction %d.", gate_id, gate_faction);
		}
		case 8: // LinkID
		{
			new gate_link;
			if(sscanf(nextParams, "dd", gate_id, gate_link))
				return SendSyntaxMessage(playerid, "/gatemenu linkid <gate id> <gate id link>");

			if(!Gate_Exists(gate_id) || !Gate_Exists(gate_link))
				return SendErrorMessage(playerid, "Salah satu Gate ID tidak terdaftar.");

			GateData[gate_id][gateLinkID] = GateData[gate_link][gateID];
			GateData[gate_link][gateLinkID] = GateData[gate_id][gateID];
			Gate_Save(gate_id, SAVE_GATE_LINKID);
			Gate_Save(gate_link, SAVE_GATE_LINKID);
			SendServerMessage(playerid, "Gate #%d telah dihubungkan dengan Gate #%d.", gate_id, gate_link);
		}
		case 9: // Remove LinkID
		{
			if(sscanf(nextParams, "d", gate_id))
				return SendSyntaxMessage(playerid, "/gatemenu removelinkid <gate id>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			GateData[gate_id][gateLinkID] = -1;
			Gate_Save(gate_id, SAVE_GATE_LINKID);
			foreach(new i : Gates) if(GateData[i][gateLinkID] == GateData[gate_id][gateID]) {
				GateData[i][gateLinkID] = -1;
				Gate_Save(i, SAVE_GATE_LINKID);
				break;
			}
			SendServerMessage(playerid, "Link pada Gate #%d dihapus.", gate_id);
		}
		case 10: // Speed
		{
			new Float:speed;
			if (sscanf(nextParams, "df", gate_id, speed))
				return SendSyntaxMessage(playerid, "/gatemenu speed <gate id> <speed>");

			if (!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if (speed < 0.5 || speed > 20.0)
				return SendErrorMessage(playerid, "Speed harus antara 0.5 - 20.0.");

			GateData[gate_id][gateSpeed] = speed;
			Gate_Save(gate_id, SAVE_GATE_MOVE);
			SendServerMessage(playerid, "Speed Gate #%d diubah menjadi %.1f.", gate_id, speed);
		}
		case 11: // Workshop
		{
			new gate_workshop;
			if(sscanf(nextParams, "dd", gate_id, gate_workshop))
				return SendSyntaxMessage(playerid, "/gatemenu workshop <gate id> <workshop id (-1 disable)>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if (gate_workshop != -1 && !Iter_Contains(Workshop, gate_workshop))
				return SendErrorMessage(playerid, "Workshop ID tidak terdaftar.");

			GateData[gate_id][gateWorkshop] = (gate_workshop == -1) ? (-1) : (gate_workshop);
			Gate_Save(gate_id, SAVE_GATE_WORKSHOP);
			SendServerMessage(playerid, "Gate #%d disetel ke workshop %d.", gate_id, gate_workshop);
		}
		case 12: // Vw
		{
			new vw;
			if (sscanf(nextParams, "dd", gate_id, vw))
				return SendSyntaxMessage(playerid, "/gatemenu vw <gate id> <virtual world>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			GateData[gate_id][gateWorld] = vw;
			Streamer_SetIntData(STREAMER_TYPE_OBJECT, GateData[gate_id][gateObject], E_STREAMER_WORLD_ID, vw);
			Streamer_Update(playerid);
			Gate_Save(gate_id, SAVE_GATE_WORLD);
			SendServerMessage(playerid, "VW Gate #%d diubah ke %d.", gate_id, vw);
		}
		case 13: // Int
		{
			new interior;
			if (sscanf(nextParams, "dd", gate_id, interior))
				return SendSyntaxMessage(playerid, "/gatemenu int <gate id> <interior id>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			GateData[gate_id][gateInterior] = interior;
			Streamer_SetIntData(STREAMER_TYPE_OBJECT, GateData[gate_id][gateObject], E_STREAMER_INTERIOR_ID, interior);
			Streamer_Update(playerid);
			Gate_Save(gate_id, SAVE_GATE_INTERIOR);
			SendServerMessage(playerid, "Interior Gate #%d diubah ke %d.", gate_id, interior);
		}
		case 14: // House
		{
			new house;
			if (sscanf(nextParams, "dd", gate_id, house))
				return SendSyntaxMessage(playerid, "/gatemenu house <gate id> <house id (-1 disable)>");

			if(!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if (house != -1 && !Iter_Contains(Houses, house))
				return SendErrorMessage(playerid, "House ID tidak valid.");

			GateData[gate_id][gateHouse] = (house == -1) ? (-1) : (HouseData[house][houseID]);
			Gate_Save(gate_id, SAVE_GATE_HOUSE);
			SendServerMessage(playerid, "Gate #%d disetel ke house %d.", gate_id, house);
		}
		case 15: // Model
		{
			new modelId;
			if (sscanf(nextParams, "dd", gate_id, modelId))
				return SendSyntaxMessage(playerid, "/gatemenu model <gate id> <model id>");

			if (!Gate_Exists(gate_id))
				return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

			if (modelId < 300 || modelId > 20000)
				return SendErrorMessage(playerid, "Model ID harus antara 300 - 20000.");

			Gate_SetModel(gate_id, modelId);
			SendServerMessage(playerid, "Model Gate #%d diganti ke %d.", gate_id, modelId);
		}
		default: SendSyntaxMessage(playerid, "/gatemenu [create/delete/pos/move/password/radius/faction/linkid/removelinkid/speed/workshop/vw/int/house/model]");
	}
	return 1;
}

CMD:creategate(playerid, params[])
{
	if (CheckAdmin(playerid, 6))
		return PermissionError(playerid);

	if (!isnull(params)) {
		return cmd_gatemenu(playerid, sprintf("create %s", params));
	}

	Dialog_Show(playerid, GLGate_CreatePreset, DIALOG_STYLE_LIST,
		"Green Line | Pilih Object Gate",
		"980 - Gerbang Besar Bandara (Airport Gate)\n\
		971 - Pintu Baja Besar (Sliding Metal Gate)\n\
		988 - Pintu Gerbang Sedang (Small Sliding)\n\
		968 - Palang Pintu Otomatis (Barrier Arm)\n\
		969 - Pagar Dorong (Sliding Fence)\n\
		2933 - Pintu Garasi (Garage Door)\n\
		19313 - Pagar Pembatas (Security Barrier)\n\
		Input Model ID Object Sendiri...",
		"Buat", "Batal");
	return 1;
}

CMD:editgate(playerid, params[])
{
	if (CheckAdmin(playerid, 6))
		return PermissionError(playerid);

	new gate_id = -1;
	if (isnull(params)) {
		gate_id = Gate_Nearest(playerid);
		if (gate_id == -1)
			return SendSyntaxMessage(playerid, "/editgate [gate id] (atau berdiri dekat gate)");
	} else {
		if (sscanf(params, "d", gate_id))
			return SendSyntaxMessage(playerid, "/editgate [gate id]");
	}
	return GLGate_OpenEditDialog(playerid, gate_id);
}

CMD:deletegate(playerid, params[])
{
	if (CheckAdmin(playerid, 6))
		return PermissionError(playerid);

	new gate_id = -1;
	if (isnull(params)) {
		gate_id = Gate_Nearest(playerid);
		if (gate_id == -1)
			return SendSyntaxMessage(playerid, "/deletegate [gate id] (atau berdiri dekat gate)");
	} else {
		if (sscanf(params, "d", gate_id))
			return SendSyntaxMessage(playerid, "/deletegate [gate id]");
	}
	return cmd_gatemenu(playerid, sprintf("delete %d", gate_id));
}

CMD:gate(playerid, params[])
{
	if (!SQL_IsLogged(playerid) || !SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid))
		return SendErrorMessage(playerid, "Kamu harus login dan spawn terlebih dahulu.");

	new gate_id = Gate_Nearest(playerid);
	if (gate_id == -1)
		return SendErrorMessage(playerid, "Tidak ada gate di dekat posisimu!");

	new houseid = GetHouseByID(Gate_House(gate_id));
	if ((Gate_Faction(gate_id) != -1) && GetPlayerFactionID(playerid) != Gate_Faction(gate_id) && AccountData[playerid][pAdmin] < 6)
		return SendErrorMessage(playerid, "Gate ini terkunci khusus anggota faksi terkait.");

	if ((Gate_Workshop(gate_id) != -1) && !Workshop_IsOwner(playerid, Gate_Workshop(gate_id)) && !Workshop_Employe(playerid, Gate_Workshop(gate_id)) && AccountData[playerid][pAdmin] < 6)
		return SendErrorMessage(playerid, "Gate ini terkunci khusus pemilik/pegawai workshop.");

	if ((houseid != -1) && !House_IsOwner(playerid, houseid) && AccountData[playerid][pAdmin] < 6)
		return SendErrorMessage(playerid, "Gate ini terkunci khusus pemilik rumah.");

	if (!strcmp(GateData[gate_id][gatePassword], "none", true) || isnull(GateData[gate_id][gatePassword])) {
		Gate_Operate(gate_id);
		SendServerMessage(playerid, "Gate #%d %s.", gate_id, (GateData[gate_id][gateStatus] == GATE_OPEN) ? "dibuka" : "ditutup");
		return 1;
	}

	if (!isnull(params)) {
		if (!strcmp(params, GateData[gate_id][gatePassword], false)) {
			Gate_Operate(gate_id);
			SendServerMessage(playerid, "Kode diterima. Gate #%d %s.", gate_id, (GateData[gate_id][gateStatus] == GATE_OPEN) ? "dibuka" : "ditutup");
		} else {
			SendErrorMessage(playerid, "Kode gate salah!");
		}
		return 1;
	}

	Gate_PromptPassword(playerid, gate_id);
	return 1;
}

CMD:gotogate(playerid, params[])
{
	if (CheckAdmin(playerid, 1))
		return PermissionError(playerid);

	new gate_id;
	if(sscanf(params, "d", gate_id))
		return SendSyntaxMessage(playerid, "/gotogate [gate id]");

	if(!Gate_Exists(gate_id))
		return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

	SetPlayerPos(playerid, GateData[gate_id][gatePosition][0], GateData[gate_id][gatePosition][1], GateData[gate_id][gatePosition][2]);
	SetPlayerFacingAngle(playerid, GateData[gate_id][gateRotation][2]);
	SetPlayerVirtualWorld(playerid, GateData[gate_id][gateWorld]);
	SetPlayerInterior(playerid, GateData[gate_id][gateInterior]);
	SendServerMessage(playerid, "Kamu teleportasi ke Gate #%d.", gate_id);
	return 1;
}

CMD:nearestgate(playerid, params[])
{
	if (CheckAdmin(playerid, 1))
		return PermissionError(playerid);

	new gate_id = Gate_Nearest(playerid);
	SendServerMessage(playerid, "Nearest gate id: %s", (gate_id == -1) ? ("none") : sprintf("%d", gate_id));
	return 1;
}

CMD:infogate(playerid, params[])
{
	if (CheckAdmin(playerid, 1))
		return PermissionError(playerid);

	new gate_id;
	if(sscanf(params, "d", gate_id))
		return SendSyntaxMessage(playerid, "/infogate [gate id]");

	if(!Gate_Exists(gate_id))
		return SendErrorMessage(playerid, "Indeks gate tidak terdaftar.");

	Dialog_Show(playerid, ShowOnly, DIALOG_STYLE_MSGBOX, "Gate Info",
		WHITE"ID: %d\nModel: %d\nKode PIN: %s\nRadius: %d m\nSpeed: %.1f\nFaction: %d\nLinkID: %d\nVW: %d | Int: %d",
		"Tutup", "", gate_id, GateData[gate_id][gateModel], GateData[gate_id][gatePassword],
		GateData[gate_id][gateRadius], GateData[gate_id][gateSpeed], GetFactionByID(GateData[gate_id][gateFaction]),
		GateData[gate_id][gateLinkID], GateData[gate_id][gateWorld], GateData[gate_id][gateInterior]);
	return 1;
}

CMD:gatehelp(playerid, params[])
{
	if (CheckAdmin(playerid, 1))
		return PermissionError(playerid);

	SendServerMessage(playerid, "Gate Commands: /creategate, /editgate, /deletegate, /gatemenu, /gate [kode], /gotogate, /nearestgate, /infogate.");
	return 1;
}

// ========================= GATE ADMIN DIALOGS =========================

Dialog:GLGate_CreatePreset(playerid, response, listitem, inputtext[])
{
	if (!response) return 1;
	static const presetModels[7] = {980, 971, 988, 968, 969, 2933, 19313};
	if (listitem >= 0 && listitem < 7) {
		return cmd_gatemenu(playerid, sprintf("create %d", presetModels[listitem]));
	}
	Dialog_Show(playerid, GLGate_CreateCustomModel, DIALOG_STYLE_INPUT,
		"Create Gate - Custom Model", WHITE"Masukkan Model ID object SA-MP (contoh: 980, 971, 988):", "Buat", "Kembali");
	return 1;
}

Dialog:GLGate_CreateCustomModel(playerid, response, listitem, inputtext[])
{
	if (!response) return cmd_creategate(playerid, "");
	new modelId;
	if (sscanf(inputtext, "d", modelId) || modelId < 300 || modelId > 20000)
		return SendErrorMessage(playerid, "Model ID harus angka antara 300 - 20000.");
	return cmd_gatemenu(playerid, sprintf("create %d", modelId));
}

Dialog:GLGate_EditMenu(playerid, response, listitem, inputtext[])
{
	if (!response) return 1;
	new gate_id = gGate_EditTarget[playerid];
	if (!Gate_Exists(gate_id)) return SendErrorMessage(playerid, "Gate sudah tidak ada.");

	switch (listitem) {
		case 0: {
			editGateID[playerid] = gate_id;
			editGateMode[playerid] = EDIT_GATE_POS;
			EditDynamicObject(playerid, Gate_ObjectID(gate_id));
			SendServerMessage(playerid, "Geser/putar objek untuk mengatur Posisi TERTUTUP, lalu klik icon Save.");
		}
		case 1: {
			editGateID[playerid] = gate_id;
			editGateMode[playerid] = EDIT_GATE_MOVE;
			EditDynamicObject(playerid, Gate_ObjectID(gate_id));
			SendServerMessage(playerid, "Geser/putar objek ke Posisi TERBUKA, lalu klik icon Save.");
		}
		case 2: {
			Dialog_Show(playerid, GLGate_SetPin, DIALOG_STYLE_INPUT,
				sprintf("Gate #%d - Kode PIN", gate_id),
				WHITE"Masukkan Kode PIN gate (1-20 karakter) atau ketik {39FF14}none {WHITE}untuk menghapus kunci kode:",
				"Simpan", "Kembali");
		}
		case 3: {
			Dialog_Show(playerid, GLGate_SetModel, DIALOG_STYLE_INPUT,
				sprintf("Gate #%d - Ubah Model", gate_id),
				WHITE"Masukkan Model ID object baru (300 - 20000):",
				"Ubah", "Kembali");
		}
		case 4: {
			Dialog_Show(playerid, GLGate_SetSpeedRad, DIALOG_STYLE_INPUT,
				sprintf("Gate #%d - Speed & Radius", gate_id),
				WHITE"Masukkan Speed dan Radius dengan format: {39FF14}[speed] [radius]\n{94A3B8}Contoh: 5.0 8  (Speed 0.5-20.0 | Radius 3-15m)",
				"Simpan", "Kembali");
		}
		case 5: {
			Dialog_Show(playerid, GLGate_SetAccess, DIALOG_STYLE_INPUT,
				sprintf("Gate #%d - Kunci Akses", gate_id),
				WHITE"Pilih tipe akses dengan format: {39FF14}[faction/house/workshop] [id]\n{94A3B8}Contoh: faction 0  atau  house 12  atau  faction -1 (lepas kunci)",
				"Simpan", "Kembali");
		}
		case 6: {
			Gate_Operate(gate_id);
			GLGate_OpenEditDialog(playerid, gate_id);
		}
		case 7: {
			gGate_EditTarget[playerid] = -1;
			cmd_gatemenu(playerid, sprintf("delete %d", gate_id));
		}
	}
	return 1;
}

Dialog:GLGate_SetPin(playerid, response, listitem, inputtext[])
{
	new gate_id = gGate_EditTarget[playerid];
	if (!response) return GLGate_OpenEditDialog(playerid, gate_id);
	if (!Gate_Exists(gate_id)) return SendErrorMessage(playerid, "Gate tidak terdaftar.");
	if (isnull(inputtext) || strlen(inputtext) > 20)
		return SendErrorMessage(playerid, "Kode PIN harus 1 - 20 karakter (ketik 'none' untuk tanpa kode).");

	format(GateData[gate_id][gatePassword], 24, "%s", inputtext);
	Gate_Save(gate_id, SAVE_GATE_PASSWORD);
	SendServerMessage(playerid, "Kode Gate #%d diubah menjadi: %s", gate_id, inputtext);
	return GLGate_OpenEditDialog(playerid, gate_id);
}

Dialog:GLGate_SetModel(playerid, response, listitem, inputtext[])
{
	new gate_id = gGate_EditTarget[playerid];
	if (!response) return GLGate_OpenEditDialog(playerid, gate_id);
	new modelId;
	if (sscanf(inputtext, "d", modelId) || modelId < 300 || modelId > 20000)
		return SendErrorMessage(playerid, "Model ID harus antara 300 - 20000.");
	Gate_SetModel(gate_id, modelId);
	SendServerMessage(playerid, "Model Gate #%d diganti ke %d.", gate_id, modelId);
	return GLGate_OpenEditDialog(playerid, gate_id);
}

Dialog:GLGate_SetSpeedRad(playerid, response, listitem, inputtext[])
{
	new gate_id = gGate_EditTarget[playerid];
	if (!response) return GLGate_OpenEditDialog(playerid, gate_id);
	new Float:spd, rad;
	if (sscanf(inputtext, "fd", spd, rad) || spd < 0.5 || spd > 20.0 || rad < 3 || rad > 15)
		return SendErrorMessage(playerid, "Format: [speed 0.5-20.0] [radius 3-15]. Contoh: 5.0 8");
	GateData[gate_id][gateSpeed] = spd;
	GateData[gate_id][gateRadius] = rad;
	Gate_Save(gate_id, SAVE_GATE_MOVE);
	Gate_Save(gate_id, SAVE_GATE_RADIUS);
	SendServerMessage(playerid, "Speed %.1f & Radius %dm tersimpan pada Gate #%d.", spd, rad, gate_id);
	return GLGate_OpenEditDialog(playerid, gate_id);
}

Dialog:GLGate_SetAccess(playerid, response, listitem, inputtext[])
{
	new gate_id = gGate_EditTarget[playerid];
	if (!response) return GLGate_OpenEditDialog(playerid, gate_id);
	new kind[16], val;
	if (sscanf(inputtext, "s[16]d", kind, val))
		return SendErrorMessage(playerid, "Format: [faction/house/workshop] [id]");
	cmd_gatemenu(playerid, sprintf("%s %d %d", kind, gate_id, val));
	return GLGate_OpenEditDialog(playerid, gate_id);
}
