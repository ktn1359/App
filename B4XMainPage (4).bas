' Shared by B4A and B4i (B4XPages). Replace the code of B4XMainPage with this.
' B4A libraries: B4XPages, XUI, OkHttpUtils2, JSON, JavaObject
' B4i libraries: B4XPages, iXUI, iNetwork, iHttpUtils2, iJSON
Sub Class_Globals
	Private Root As B4XView
	Private xui As XUI
	Private Pending As Int
	Private Const MAX_PARALLEL As Int = 30
	Private Found As Map
	Private Expected As Int
	Private sv As ScrollView
	Private RowLabels As Map
	Private Busy, Unknown As Map
	Private ScanId As Int
	Private Scanning As Boolean
	#If B4A
	Private txtCount, txtIp As EditText
	Private btnScan As Button
	Private lblStatus As Label
	#Else
	Private txtCount, txtIp As TextField
	Private btnScan As Button
	Private lblStatus As Label
	Private Server As ServerSocket
	#End If
End Sub

Public Sub Initialize
	Found.Initialize
	RowLabels.Initialize
	Busy.Initialize
	Unknown.Initialize
End Sub

Private Sub B4XPage_Created (Root1 As B4XView)
	Root = Root1
	Root.Color = xui.Color_White
	txtCount.Initialize("txtCount")
	txtIp.Initialize("txtIp")
	lblStatus.Initialize("")
	#If B4A
	txtCount.InputType = txtCount.INPUT_TYPE_NUMBERS
	txtCount.Hint = "تعداد دستگاهها (اختیاری)"
	txtCount.TextColor = Colors.Black
	txtIp.Hint = "IP گوشی (خودکار)"
	txtIp.TextColor = Colors.Black
	lblStatus.TextColor = Colors.Black
	btnScan.Initialize("btnScan")
	#Else
	txtCount.HintText = "تعداد دستگاهها (اختیاری)"
	txtIp.HintText = "IP گوشی (خودکار)"
	btnScan.Initialize("btnScan", btnScan.STYLE_SYSTEM)
	lblStatus.Multiline = True
	Server.Initialize(0, "Server")
	#End If
	btnScan.Text = "scan_new_device"
	Dim w As Int = Root.Width - 20dip
	Root.AddView(txtCount, 10dip, 10dip, w, 50dip)
	Root.AddView(txtIp, 10dip, 65dip, w, 50dip)
	Root.AddView(btnScan, 10dip, 120dip, w, 55dip)
	Root.AddView(lblStatus, 10dip, 180dip, w, 45dip)
	#If B4A
	sv.Initialize(Root.Height - 230dip)
	#Else
	sv.Initialize("sv", w, Root.Height - 230dip)
	#End If
	Root.AddView(sv, 0, 230dip, Root.Width, Root.Height - 230dip)
	ShowMyIp
End Sub

Private Sub GetIps As String
	Dim manual As String = txtIp.Text.Trim
	If manual <> "" Then Return manual
	#If B4A
	Dim jo As JavaObject = Me
	Return jo.RunMethod("localIps", Null)
	#Else
	Dim ip As String = Server.GetMyWifiIP
	'iPhone hotspot
	If ip = "127.0.0.1" Then ip = "172.20.10.1"
	Return ip
	#End If
End Sub

Private Sub ShowMyIp
	Dim ips As String = GetIps
	If txtIp.Text.Trim <> "" Then Return
	If ips = "" Then ips = "وصل نیست"
	#If B4A
	txtIp.Hint = "IP گوشی: " & ips
	#Else
	txtIp.HintText = "IP گوشی: " & ips
	#End If
End Sub

Private Sub B4XPage_Foreground
	ShowMyIp
End Sub

Private Sub btnScan_Click
	If Scanning Then Return
	Dim ips As String = GetIps
	If ips.Contains(".") = False Then
		lblStatus.Text = "به WiFi وصل شوید یا Hotspot را روشن کنید"
		Return
	End If
	Scanning = True
	ScanId = ScanId + 1
	Dim myScan As Int = ScanId
	btnScan.Enabled = False
	Found.Initialize
	Unknown.Initialize
	Busy.Initialize
	Dim content As B4XView = sv.Panel
	content.RemoveAllViews
	SetContentHeight(0)
	RowLabels.Initialize
	Expected = 0
	If IsNumber(txtCount.Text) Then Expected = txtCount.Text
	For attempt = 1 To 2
		For Each ip As String In Regex.Split(";", ips)
			Dim prefix As String = ip.SubString2(0, ip.LastIndexOf(".") + 1)
			For i = 1 To 254
				Do While Pending >= MAX_PARALLEL And myScan = ScanId And Done = False
					Sleep(20)
				Loop
				If myScan <> ScanId Then Return
				If Done Then Exit
				lblStatus.Text = "اسکن دور " & attempt & ": " & i & " از 254"
				Dim target As String = prefix & i
				If target <> ip Then
					Dim j As HttpJob
					j.Initialize("disc", Me)
					j.Tag = Array As Object(myScan, target)
					j.Download("http://" & target & "/discover")
					j.GetRequest.Timeout = 2000
					Pending = Pending + 1
				End If
			Next
			If Done Then Exit
		Next
		Do While Pending > 0 And myScan = ScanId And Done = False
			Sleep(50)
		Loop
		If myScan <> ScanId Then Return
		If Done Then Exit
		If GetIps <> ips Then
			FinishScan("شبکه تغییر کرد، دوباره اسکن کنید")
			Return
		End If
	Next
	FinishScan("پایان: " & Found.Size & " دستگاه پیدا شد" & CRLF & "IP گوشی: " & ips)
End Sub

Private Sub FinishScan (message As String)
	'late replies of this scan are ignored from now on
	ScanId = ScanId + 1
	Scanning = False
	btnScan.Enabled = True
	lblStatus.Text = message
End Sub

Private Sub B4XPage_Background
	If Scanning Then FinishScan("اسکن متوقف شد، دوباره اسکن کنید")
End Sub

Private Sub Done As Boolean
	Return Expected > 0 And Found.Size >= Expected
End Sub

Private Sub JobDone (Job As HttpJob)
	If Job.JobName = "disc" Then
		Pending = Pending - 1
		Dim info() As Object = Job.Tag
		If info(0) = ScanId And Job.Success And Done = False Then
			Dim m As Map = ParseDevice(Job.GetString, info(1))
			If m.IsInitialized Then
				Dim mac As String = m.Get("mac")
				If Found.ContainsKey(mac) = False Then
					Found.Put(mac, m)
					AddRow(m)
				End If
			End If
		End If
	Else
		CommandDone(Job)
	End If
	Job.Release
End Sub

'returns an uninitialized map if the reply is not valid
Private Sub ParseDevice (text As String, ip As String) As Map
	Dim bad As Map
	Try
		Dim jp As JSONParser
		jp.Initialize(text)
		Dim m As Map = jp.NextObject
		Dim mac As String = m.Get("mac")
		If Regex.IsMatch("([0-9A-F]{2}:){5}[0-9A-F]{2}", mac.ToUpperCase) = False Then Return bad
		If m.Get("ip") <> ip Then Return bad
		Dim relays As List = m.Get("relays")
		If relays.Size < 1 Or relays.Size > 16 Then Return bad
		For Each r As Int In relays
			If r <> 0 And r <> 1 Then Return bad
		Next
		Dim items As List = m.Get("timers")
		For Each t As Map In items
			Dim relay As Int = t.Get("relay")
			Dim hh As Int = t.Get("hour")
			Dim mm As Int = t.Get("minute")
			Dim duration As Long = t.Get("duration")
			If relay < 1 Or relay > relays.Size Or hh < 0 Or hh > 23 Or mm < 0 Or mm > 59 Or duration < 0 Then Return bad
		Next
		Return m
	Catch
		Log(LastException)
		Return bad
	End Try
End Sub

Private Sub SetContentHeight (h As Int)
	#If B4I
	sv.ContentHeight = h
	#End If
	sv.Panel.Height = h
End Sub

Private Sub AddRow (m As Map)
	Dim number As Int = Found.Size
	Dim top As Int = (number - 1) * 130dip
	Dim w As Int = Root.Width
	Dim content As B4XView = sv.Panel

	Dim lbl As Label
	lbl.Initialize("")
	#If B4I
	lbl.Multiline = True
	#End If
	content.AddView(lbl, 10dip, top, w - 20dip, 75dip)
	Dim x As B4XView = lbl
	x.TextColor = xui.Color_Black
	RowLabels.Put(m.Get("mac"), x)

	Dim bTest, bInfo As Button
	#If B4A
	bTest.Initialize("btnTest")
	bInfo.Initialize("btnInfo")
	#Else
	bTest.Initialize("btnTest", bTest.STYLE_SYSTEM)
	bInfo.Initialize("btnInfo", bInfo.STYLE_SYSTEM)
	#End If
	bTest.Text = "تست دستگاه"
	bInfo.Text = "مشخصات"
	bTest.Tag = m.Get("mac")
	bInfo.Tag = m.Get("mac")
	content.AddView(bTest, 10dip, top + 75dip, w / 2 - 15dip, 48dip)
	content.AddView(bInfo, w / 2 + 5dip, top + 75dip, w / 2 - 15dip, 48dip)

	ShowRow(m, number)
	SetContentHeight(number * 130dip)
End Sub

Private Sub ShowRow (m As Map, number As Int)
	Dim x As B4XView = RowLabels.Get(m.Get("mac"))
	x.Tag = number
	Dim state As String = RelayText(m)
	If Unknown.ContainsKey(m.Get("mac")) Then state = "وضعیت رله‌ها: نامشخص"
	x.Text = number & ") " & m.Get("device") & "  " & m.Get("location") & CRLF & m.Get("ip") & CRLF & state
End Sub

Private Sub btnTest_Click
	Dim b As Button = Sender
	Dim mac As String = b.Tag
	If Busy.ContainsKey(mac) Then Return
	Dim m As Map = Found.Get(mac)
	If Unknown.ContainsKey(mac) Then
		CheckStatus(mac)
		Return
	End If
	Dim relays As List = m.Get("relays")
	'any relay on -> all off, otherwise all on
	Dim state As Int = 1
	For i = 0 To relays.Size - 1
		If relays.Get(i) = 1 Then state = 0
	Next
	SendCommand("test", mac, "/allrelay?state=" & state & "&mac=" & mac, state)
End Sub

Private Sub CheckStatus (mac As String)
	SendCommand("status", mac, "/discover", -1)
End Sub

Private Sub SendCommand (name As String, mac As String, path As String, state As Int)
	Dim m As Map = Found.Get(mac)
	Busy.Put(mac, True)
	Dim j As HttpJob
	j.Initialize(name, Me)
	j.Tag = Array As Object(mac, state)
	j.Download("http://" & m.Get("ip") & path)
	j.GetRequest.Timeout = 3000
End Sub

Private Sub CommandDone (Job As HttpJob)
	Dim info() As Object = Job.Tag
	Dim mac As String = info(0)
	If Found.ContainsKey(mac) = False Then Return
	Busy.Remove(mac)
	Dim m As Map = Found.Get(mac)
	Dim ok As Boolean = False
	If Job.Success Then
		Try
			If Job.JobName = "status" Then
				Dim fresh As Map = ParseDevice(Job.GetString, m.Get("ip"))
				If fresh.IsInitialized Then
					If fresh.Get("mac") = mac Then
						Found.Put(mac, fresh)
						m = fresh
						ok = True
					End If
				End If
			Else
				Dim jp As JSONParser
				jp.Initialize(Job.GetString)
				Dim reply As Map = jp.NextObject
				Dim relays As List = reply.Get("relays")
				Dim applied As Boolean = reply.Get("applied")
				If reply.Get("mac") = mac And applied Then
					ok = True
					For Each r As Int In relays
						If r <> info(1) Then ok = False
					Next
					If ok Then m.Put("relays", relays)
				End If
			End If
		Catch
			Log(LastException)
		End Try
	End If
	If ok Then
		Unknown.Remove(mac)
	Else
		Unknown.Put(mac, True)
	End If
	Dim x As B4XView = RowLabels.Get(mac)
	ShowRow(m, x.Tag)
	If ok = False Then
		If Job.JobName = "test" Then
			'outcome unknown: read the real state, do not resend the command
			CheckStatus(mac)
		Else
			xui.MsgboxAsync("وضعیت دستگاه نامشخص است. برای بررسی دوباره دکمه تست را بزنید.", "تست دستگاه")
		End If
	End If
End Sub

Private Sub btnInfo_Click
	Dim b As Button = Sender
	xui.MsgboxAsync(Details(Found.Get(b.Tag)), "مشخصات دستگاه")
End Sub

Private Sub RelayText (m As Map) As String
	Dim relays As List = m.Get("relays")
	Dim result As String = ""
	For i = 0 To relays.Size - 1
		Dim state As String = "خاموش"
		If relays.Get(i) = 1 Then state = "روشن"
		result = result & (i + 1) & ":" & state & "  "
	Next
	Return result
End Sub

Private Sub Details (m As Map) As String
	Dim relays As List = m.Get("relays")
	Dim d As String = "نام: " & m.Get("device") & CRLF & "محل نصب: " & m.Get("location")
	d = d & CRLF & "IP: " & m.Get("ip") & CRLF & "MAC: " & m.Get("mac")
	d = d & CRLF & "Firmware: " & m.Get("fw")
	d = d & CRLF & "سخت‌افزار: " & m.Get("chip") & "  type " & m.Get("hw_type") & "  flash " & m.Get("flash_kb") & "KB"
	d = d & CRLF & "I2C: " & m.Get("i2c")
	d = d & CRLF & "تعداد رله: " & relays.Size & CRLF & RelayText(m)
	Dim items As List = m.Get("timers")
	d = d & CRLF & "تایمرهای فعال: " & items.Size
	For Each t As Map In items
		'device stores UTC
		Dim hh As Int = t.Get("hour")
		Dim mm As Int = t.Get("minute")
		Dim total As Int = (hh * 60 + mm + Round(DateTime.TimeZoneOffset * 60) + 1440) Mod 1440
		Dim kind As String = "تایمر"
		If t.Get("blinker") = 1 Then kind = "چشمک‌زن"
		d = d & CRLF & "رله " & t.Get("relay") & " - " & kind & " - " & NumberFormat(Floor(total / 60), 2, 0) & ":" & NumberFormat(total Mod 60, 2, 0) & " - مدت " & t.Get("duration") & " ثانیه"
	Next
	Return d
End Sub

#If JAVA
public static String localIps() throws Exception {
	StringBuilder sb = new StringBuilder();
	for (java.net.NetworkInterface ni : java.util.Collections.list(java.net.NetworkInterface.getNetworkInterfaces())) {
		String n = ni.getName();
		if (!ni.isUp() || ni.isLoopback() || n.matches("(rmnet|ccmni|tun|ppp|dummy|clat|v4-|pdp).*")) continue;
		for (java.net.InetAddress a : java.util.Collections.list(ni.getInetAddresses())) {
			if (a instanceof java.net.Inet4Address && a.isSiteLocalAddress()) {
				if (sb.length() > 0) sb.append(';');
				sb.append(a.getHostAddress());
			}
		}
	}
	return sb.toString();
}
#End If
