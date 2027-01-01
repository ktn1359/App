//  GET /discover                      -> device info (JSON)
//  GET /setlocation?name=Kitchen      -> save install location
//  GET /allrelay?state=1|0&mac=..     -> all relays ON / OFF (installer test)
const char LOCATION_FILE[] = "/location.txt";
const char LOCATION_TMP[]  = "/location.tmp";

String locationCache;
bool locationLoaded = false;

String jsonEscape(const String &s)
{
    String out;
    out.reserve(s.length() + 8);
    for (unsigned int i = 0; i < s.length(); i++)
    {
        char c = s[i];
        if (c == '"' || c == '\\') { out += '\\'; out += c; }
        else if ((uint8_t)c < 0x20)
        {
            char buf[7];
            snprintf(buf, sizeof(buf), "\\u%04x", c);
            out += buf;
        }
        else out += c;
    }
    return out;
}

bool validName(const String &s)
{
    if (s.length() > 60) return false;
    for (unsigned int i = 0; i < s.length(); )
    {
        uint8_t c = s[i];
        uint8_t extra;
        if (c < 0x20 || c == 0x7F) return false;
        if (c < 0x80) extra = 0;
        else if (c >= 0xC2 && c <= 0xDF) extra = 1;
        else if (c >= 0xE0 && c <= 0xEF) extra = 2;
        else if (c >= 0xF0 && c <= 0xF4) extra = 3;
        else return false;
        i++;
        while (extra--)
        {
            if (i >= s.length() || ((uint8_t)s[i] & 0xC0) != 0x80) return false;
            i++;
        }
    }
    return true;
}

String readFileText(const char *path)
{
    File f = LittleFS.open(path, "r");
    if (!f) return String();
    String s = f.readString();
    f.close();
    return s;
}

const String &readLocation()
{
    if (!locationLoaded)
    {
        locationCache = readFileText(LOCATION_FILE);
        locationLoaded = true;
    }
    return locationCache;
}

String relayJson()
{
    String s = "[";
    for (byte i = 0; i < TOUCH_COUNT; i++)
    {
        if (i) s += ',';
        s += relayState[i] ? '1' : '0';
    }
    s += ']';
    return s;
}

void sendResult(int code, const String &body)
{
    server.send(code, "application/json", body);
}

void handleSetLocation()
{
    String name = server.arg("name");

    if (!server.hasArg("name") || !validName(name))
    {
        sendResult(400, "{\"ok\":false,\"saved\":false,\"error\":\"bad_name\"}");
        return;
    }

    bool saved = (readLocation() == name);   // unchanged: no flash write
    if (!saved)
    {
        File f = LittleFS.open(LOCATION_TMP, "w");
        if (f)
        {
            size_t written = f.print(name);
            f.close();
            saved = written == name.length()
                    && readFileText(LOCATION_TMP) == name
                    && LittleFS.rename(LOCATION_TMP, LOCATION_FILE);
        }
        if (saved) locationCache = name;
    }

    if (!saved)
    {
        sendResult(500, "{\"ok\":false,\"saved\":false,\"error\":\"fs_write\"}");
        return;
    }
    sendResult(200, "{\"ok\":true,\"saved\":true,\"location\":\"" + jsonEscape(name) + "\"}");
}

void handleDiscover()
{
    String json;
    json.reserve(256 + MAX_TIMERS * 100);

    json += "{\"device\":\"" + jsonEscape(String(config.deviceName));
    json += "\",\"group\":\"" + jsonEscape(String(config.groupId));
    json += "\",\"location\":\"" + jsonEscape(readLocation());
    json += "\",\"ip\":\"" + WiFi.localIP().toString();
    json += "\",\"mac\":\"" + WiFi.macAddress();
    json += "\",\"fw\":\"" + String(FW_VERSION_MAJOR) + "." + String(FW_VERSION_MINOR) + "." + String(FW_VERSION_BUILD);
    json += "\",\"hw_type\":" + String(DEVICE_TYPE_CODE);
    json += ",\"chip\":\"ESP8266-" + String(ESP.getChipId(), HEX);
    json += "\",\"flash_kb\":" + String(ESP.getFlashChipRealSize() / 1024);
    json += ",\"i2c\":\"" + String(mcpOk ? "OK" : "FAIL");
    json += "\",\"relays\":" + relayJson();

    json += ",\"timers\":[";
    bool first = true;
    for (uint8_t i = 0; i < MAX_TIMERS; i++)
    {
        Timer &t = timers[i];
        if (!t.enabled) continue;
        if (!first) json += ',';
        first = false;

        json += "{\"relay\":" + String(t.relayIndex + 1);
        json += ",\"blinker\":" + String(t.mode == TIMER_MODE_BLINKER ? 1 : 0);
        json += ",\"hour\":" + String(t.hour);
        json += ",\"minute\":" + String(t.minute);
        json += ",\"duration\":" + String(t.durationSeconds);
        json += '}';
    }
    json += "]}";

    sendResult(200, json);
}

void handleAllRelay()
{
    String state = server.arg("state");

    if (state != "0" && state != "1")
    {
        sendResult(400, "{\"ok\":false,\"applied\":false,\"error\":\"bad_state\"}");
        return;
    }
    if (!server.arg("mac").equalsIgnoreCase(WiFi.macAddress()))
    {
        sendResult(409, "{\"ok\":false,\"applied\":false,\"error\":\"wrong_device\"}");
        return;
    }

    for (byte i = 0; i < TOUCH_COUNT; i++)
        cancelAutomationForRelay(i);

    if (state == "1")
        allRelayOn();
    else
        allRelayOff();

    // flash save is deferred by the firmware (sys.relayNeedSave)
    sendResult(200, "{\"ok\":" + String(mcpOk ? "true" : "false") +
                    ",\"applied\":" + String(mcpOk ? "true" : "false") +
                    ",\"save\":\"pending\",\"mac\":\"" + WiFi.macAddress() +
                    "\",\"relays\":" + relayJson() + "}");
}
