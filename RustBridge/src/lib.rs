use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, ServerName, UnixTime};
use rustls::{ClientConfig, ClientConnection, DigitallySignedStruct, SignatureScheme, StreamOwned};
use serde_json::{json, Value as JsonValue};
use std::ffi::{CStr, CString};
use std::fs::File;
use std::io::{self, Cursor, Read, Write};
use std::net::{SocketAddr, TcpStream, ToSocketAddrs};
use std::os::raw::c_char;
use std::sync::Arc;
use std::time::Duration;

const LOCKDOWN_PORT: u16 = 62078;
const AFC_MAGIC: &[u8; 8] = b"CFA6LPAA";
const AFC_OP_STATUS: u64 = 0x01;
const AFC_OP_DATA: u64 = 0x02;
const AFC_OP_READ_DIR: u64 = 0x03;
const AFC_OP_REMOVE_PATH: u64 = 0x08;
const AFC_OP_GET_FILE_INFO: u64 = 0x0A;
const AFC_OP_FILE_OPEN: u64 = 0x0D;
const AFC_OP_FILE_OPEN_RES: u64 = 0x0E;
const AFC_OP_WRITE: u64 = 0x10;
const AFC_OP_FILE_CLOSE: u64 = 0x14;
const AFC_OP_RENAME_PATH: u64 = 0x18;

#[derive(Debug)]
struct AcceptDeviceCert;

impl ServerCertVerifier for AcceptDeviceCert {
    fn verify_server_cert(
        &self,
        _end_entity: &CertificateDer<'_>,
        _intermediates: &[CertificateDer<'_>],
        _server_name: &ServerName<'_>,
        _ocsp_response: &[u8],
        _now: UnixTime,
    ) -> Result<ServerCertVerified, rustls::Error> {
        Ok(ServerCertVerified::assertion())
    }

    fn verify_tls12_signature(
        &self,
        _message: &[u8],
        _cert: &CertificateDer<'_>,
        _dss: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, rustls::Error> {
        Ok(HandshakeSignatureValid::assertion())
    }

    fn verify_tls13_signature(
        &self,
        _message: &[u8],
        _cert: &CertificateDer<'_>,
        _dss: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, rustls::Error> {
        Ok(HandshakeSignatureValid::assertion())
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        vec![
            SignatureScheme::RSA_PKCS1_SHA1,
            SignatureScheme::ECDSA_SHA1_Legacy,
            SignatureScheme::RSA_PKCS1_SHA256,
            SignatureScheme::ECDSA_NISTP256_SHA256,
            SignatureScheme::RSA_PKCS1_SHA384,
            SignatureScheme::ECDSA_NISTP384_SHA384,
            SignatureScheme::RSA_PKCS1_SHA512,
            SignatureScheme::ECDSA_NISTP521_SHA512,
            SignatureScheme::RSA_PSS_SHA256,
            SignatureScheme::RSA_PSS_SHA384,
            SignatureScheme::RSA_PSS_SHA512,
            SignatureScheme::ED25519,
        ]
    }
}

enum ConnStream {
    Plain(TcpStream),
    Tls(StreamOwned<ClientConnection, TcpStream>),
}

impl Read for ConnStream {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        match self {
            ConnStream::Plain(s) => s.read(buf),
            ConnStream::Tls(s) => s.read(buf),
        }
    }
}

impl Write for ConnStream {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        match self {
            ConnStream::Plain(s) => s.write(buf),
            ConnStream::Tls(s) => s.write(buf),
        }
    }
    fn flush(&mut self) -> io::Result<()> {
        match self {
            ConnStream::Plain(s) => s.flush(),
            ConnStream::Tls(s) => s.flush(),
        }
    }
}

struct PairingRecord {
    host_id: String,
    system_buid: String,
    udid: String,
    tls_config: Arc<ClientConfig>,
}

fn read_plist_bytes(dict: &plist::Dictionary, key: &str) -> Result<Vec<u8>, String> {
    let val = dict.get(key).ok_or_else(|| format!("Missing {} in pairing file", key))?;
    if let Some(d) = val.as_data() {
        Ok(d.to_vec())
    } else if let Some(s) = val.as_string() {
        Ok(s.as_bytes().to_vec())
    } else {
        Err(format!("Invalid format for {} in pairing file", key))
    }
}

fn load_pairing(path: &str) -> Result<PairingRecord, String> {
    let val = plist::Value::from_file(path)
        .map_err(|e| format!("Cannot read pairing file: {}", e))?;
    let dict = val
        .as_dictionary()
        .ok_or_else(|| "Pairing file is not a dictionary".to_string())?;

    let host_id = dict
        .get("HostID")
        .and_then(|v| v.as_string())
        .ok_or_else(|| "Missing HostID in pairing file".to_string())?
        .to_string();
    let system_buid = dict
        .get("SystemBUID")
        .and_then(|v| v.as_string())
        .ok_or_else(|| "Missing SystemBUID in pairing file".to_string())?
        .to_string();
    let udid = dict
        .get("UDID")
        .and_then(|v| v.as_string())
        .unwrap_or("Unknown")
        .to_string();

    let cert_pem = read_plist_bytes(dict, "HostCertificate")?;
    let key_pem = read_plist_bytes(dict, "HostPrivateKey")?;

    let certs: Vec<CertificateDer<'static>> = rustls_pemfile::certs(&mut Cursor::new(cert_pem))
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("Invalid HostCertificate PEM: {}", e))?;
    if certs.is_empty() {
        return Err("HostCertificate contains no certificates".to_string());
    }

    let key: PrivateKeyDer<'static> = rustls_pemfile::private_key(&mut Cursor::new(key_pem))
        .map_err(|e| format!("Invalid HostPrivateKey PEM: {}", e))?
        .ok_or_else(|| "HostPrivateKey is empty".to_string())?;

    let cfg = ClientConfig::builder_with_provider(Arc::new(rustls::crypto::ring::default_provider()))
        .with_safe_default_protocol_versions()
        .map_err(|e| format!("TLS version error: {}", e))?
        .dangerous()
        .with_custom_certificate_verifier(Arc::new(AcceptDeviceCert))
        .with_client_auth_cert(certs, key)
        .map_err(|e| format!("TLS client auth error: {}", e))?;

    Ok(PairingRecord {
        host_id,
        system_buid,
        udid,
        tls_config: Arc::new(cfg),
    })
}

fn tcp_connect(ip: &str, port: u16) -> Result<TcpStream, String> {
    let addr: SocketAddr = format!("{}:{}", ip, port)
        .to_socket_addrs()
        .map_err(|e| format!("Address {}:{}: {}", ip, port, e))?
        .next()
        .ok_or_else(|| format!("Cannot resolve {}:{}", ip, port))?;
    let tcp = TcpStream::connect_timeout(&addr, Duration::from_secs(6))
        .map_err(|e| format!("Connect {}:{} failed (check LocalDevVPN): {}", ip, port, e))?;
    let _ = tcp.set_read_timeout(Some(Duration::from_secs(15)));
    let _ = tcp.set_write_timeout(Some(Duration::from_secs(15)));
    Ok(tcp)
}

fn wrap_tls(tcp: TcpStream, tls_cfg: Arc<ClientConfig>) -> Result<ConnStream, String> {
    let sni = ServerName::try_from("localhost".to_string())
        .map_err(|e| format!("Invalid SNI: {}", e))?;
    let conn = ClientConnection::new(tls_cfg, sni)
        .map_err(|e| format!("TLS init failed: {}", e))?;
    Ok(ConnStream::Tls(StreamOwned::new(conn, tcp)))
}

fn send_plist(stream: &mut ConnStream, dict: plist::Dictionary) -> Result<(), String> {
    let mut xml = Vec::new();
    plist::Value::Dictionary(dict)
        .to_writer_xml(&mut xml)
        .map_err(|e| format!("Plist encode error: {}", e))?;
    let len = (xml.len() as u32).to_be_bytes();
    stream.write_all(&len).map_err(|e| format!("Write len failed: {}", e))?;
    stream.write_all(&xml).map_err(|e| format!("Write plist failed: {}", e))?;
    stream.flush().map_err(|e| format!("Flush failed: {}", e))
}

fn recv_plist(stream: &mut ConnStream) -> Result<plist::Dictionary, String> {
    let mut len_buf = [0u8; 4];
    stream
        .read_exact(&mut len_buf)
        .map_err(|e| format!("Read plist length failed: {}", e))?;
    let len = u32::from_be_bytes(len_buf) as usize;
    if len == 0 || len > 32 * 1024 * 1024 {
        return Err(format!("Invalid plist packet size: {}", len));
    }
    let mut buf = vec![0u8; len];
    stream
        .read_exact(&mut buf)
        .map_err(|e| format!("Read plist body failed: {}", e))?;
    let val = plist::Value::from_reader(Cursor::new(buf))
        .map_err(|e| format!("Plist decode failed: {}", e))?;
    val.into_dictionary()
        .ok_or_else(|| "Device returned non-dictionary plist".to_string())
}

fn lockdown_start_session(ip: &str, pair: &PairingRecord) -> Result<(ConnStream, String), String> {
    let tcp = tcp_connect(ip, LOCKDOWN_PORT)?;
    let mut stream = ConnStream::Plain(tcp);

    let mut req = plist::Dictionary::new();
    req.insert("Request".into(), plist::Value::String("StartSession".into()));
    req.insert("HostID".into(), plist::Value::String(pair.host_id.clone()));
    req.insert("SystemBUID".into(), plist::Value::String(pair.system_buid.clone()));
    send_plist(&mut stream, req)?;

    let resp = recv_plist(&mut stream)?;
    if let Some(err) = resp.get("Error").and_then(|v| v.as_string()) {
        return Err(format!("Lockdownd StartSession rejected: {}", err));
    }
    let session_id = resp
        .get("SessionID")
        .and_then(|v| v.as_string())
        .unwrap_or("")
        .to_string();
    let enable_ssl = resp
        .get("EnableSessionSSL")
        .and_then(|v| v.as_boolean())
        .unwrap_or(false);

    if enable_ssl {
        let raw_tcp = match stream {
            ConnStream::Plain(t) => t,
            ConnStream::Tls(_) => unreachable!(),
        };
        stream = wrap_tls(raw_tcp, pair.tls_config.clone())?;
    }

    Ok((stream, session_id))
}

fn start_service(ip: &str, pair: &PairingRecord, service: &str) -> Result<ConnStream, String> {
    let (mut ld, _sid) = lockdown_start_session(ip, pair)?;
    let mut req = plist::Dictionary::new();
    req.insert("Request".into(), plist::Value::String("StartService".into()));
    req.insert("Service".into(), plist::Value::String(service.into()));
    send_plist(&mut ld, req)?;

    let resp = recv_plist(&mut ld)?;
    if let Some(err) = resp.get("Error").and_then(|v| v.as_string()) {
        return Err(format!("StartService {} error: {}", service, err));
    }
    let port = resp
        .get("Port")
        .and_then(|v| v.as_unsigned_integer())
        .ok_or_else(|| format!("StartService {} returned no Port", service))? as u16;
    let ssl = resp
        .get("EnableServiceSSL")
        .and_then(|v| v.as_boolean())
        .unwrap_or(false);

    let svc_tcp = tcp_connect(ip, port)?;
    if ssl {
        wrap_tls(svc_tcp, pair.tls_config.clone())
    } else {
        Ok(ConnStream::Plain(svc_tcp))
    }
}

struct AfcClient {
    stream: ConnStream,
    packet_num: u64,
    mode: String,
}

impl AfcClient {
    fn open_house_arrest(ip: &str, pair: &PairingRecord, bundle_id: &str) -> Result<Self, String> {
        for cmd in ["VendContainer", "VendDocuments"] {
            let mut stream = start_service(ip, pair, "com.apple.mobile.house_arrest")?;
            let mut req = plist::Dictionary::new();
            req.insert("Command".into(), plist::Value::String(cmd.into()));
            req.insert("Identifier".into(), plist::Value::String(bundle_id.into()));
            send_plist(&mut stream, req)?;
            let resp = recv_plist(&mut stream)?;
            if resp.get("Status").and_then(|v| v.as_string()) == Some("Complete") {
                return Ok(Self {
                    stream,
                    packet_num: 1,
                    mode: cmd.to_string(),
                });
            }
            if cmd == "VendDocuments" {
                let err = resp
                    .get("Error")
                    .and_then(|v| v.as_string())
                    .unwrap_or("Access denied by house_arrest");
                return Err(format!("house_arrest ({}) failed: {}", bundle_id, err));
            }
        }
        Err("house_arrest failed".to_string())
    }

    fn send_packet(&mut self, op: u64, hdr_data: &[u8], body: &[u8]) -> Result<(u64, Vec<u8>, Vec<u8>), String> {
        let this_len = 40u64 + hdr_data.len() as u64;
        let entire_len = this_len + body.len() as u64;
        let num = self.packet_num;
        self.packet_num += 1;

        let mut header = Vec::with_capacity(40 + hdr_data.len());
        header.extend_from_slice(AFC_MAGIC);
        header.extend_from_slice(&entire_len.to_le_bytes());
        header.extend_from_slice(&this_len.to_le_bytes());
        header.extend_from_slice(&num.to_le_bytes());
        header.extend_from_slice(&op.to_le_bytes());
        header.extend_from_slice(hdr_data);

        self.stream.write_all(&header).map_err(|e| format!("AFC write hdr: {}", e))?;
        if !body.is_empty() {
            self.stream.write_all(body).map_err(|e| format!("AFC write body: {}", e))?;
        }
        self.stream.flush().map_err(|e| format!("AFC flush: {}", e))?;

        let mut rh = [0u8; 40];
        self.stream.read_exact(&mut rh).map_err(|e| format!("AFC read hdr: {}", e))?;
        if &rh[0..8] != AFC_MAGIC {
            return Err("Invalid AFC magic in response".to_string());
        }
        let r_entire = u64::from_le_bytes(rh[8..16].try_into().unwrap());
        let r_this = u64::from_le_bytes(rh[16..24].try_into().unwrap());
        let r_op = u64::from_le_bytes(rh[32..40].try_into().unwrap());

        let r_hdr_len = r_this.saturating_sub(40) as usize;
        let r_body_len = r_entire.saturating_sub(r_this) as usize;

        let mut r_hdr_data = vec![0u8; r_hdr_len];
        if r_hdr_len > 0 {
            self.stream.read_exact(&mut r_hdr_data).map_err(|e| format!("AFC read hdr data: {}", e))?;
        }
        let mut r_body = vec![0u8; r_body_len];
        if r_body_len > 0 {
            self.stream.read_exact(&mut r_body).map_err(|e| format!("AFC read body: {}", e))?;
        }
        Ok((r_op, r_hdr_data, r_body))
    }

    fn status_code(op: u64, hdr_data: &[u8]) -> Result<(), String> {
        if op == AFC_OP_STATUS && hdr_data.len() >= 8 {
            let code = u64::from_le_bytes(hdr_data[0..8].try_into().unwrap());
            if code == 0 {
                return Ok(());
            }
            return Err(format!("AFC error code {}", code));
        }
        Ok(())
    }

    fn path_exists(&mut self, remote_path: &str) -> bool {
        let mut p = remote_path.as_bytes().to_vec();
        p.push(0);
        match self.send_packet(AFC_OP_GET_FILE_INFO, &p, &[]) {
            Ok((AFC_OP_DATA, _, _)) => true,
            _ => false,
        }
    }

    fn read_dir(&mut self, dir: &str) -> Result<Vec<String>, String> {
        let mut p = dir.as_bytes().to_vec();
        p.push(0);
        let (op, hdr, body) = self.send_packet(AFC_OP_READ_DIR, &p, &[])?;
        Self::status_code(op, &hdr)?;
        let entries = body
            .split(|&b| b == 0)
            .filter_map(|s| std::str::from_utf8(s).ok())
            .filter(|s| !s.is_empty() && *s != "." && *s != "..")
            .map(|s| s.to_string())
            .collect();
        Ok(entries)
    }

    fn remove_path(&mut self, path: &str) -> Result<(), String> {
        let mut p = path.as_bytes().to_vec();
        p.push(0);
        let (op, hdr, _) = self.send_packet(AFC_OP_REMOVE_PATH, &p, &[])?;
        Self::status_code(op, &hdr)
    }

    fn rename_path(&mut self, from: &str, to: &str) -> Result<(), String> {
        let mut p = Vec::with_capacity(from.len() + to.len() + 2);
        p.extend_from_slice(from.as_bytes());
        p.push(0);
        p.extend_from_slice(to.as_bytes());
        p.push(0);
        let (op, hdr, _) = self.send_packet(AFC_OP_RENAME_PATH, &p, &[])?;
        Self::status_code(op, &hdr)
    }

    fn write_file(&mut self, remote_path: &str, local_path: &str) -> Result<u64, String> {
        let mut file = File::open(local_path)
            .map_err(|e| format!("Cannot open local mod file: {}", e))?;

        let mut open_hdr = Vec::with_capacity(8 + remote_path.len() + 1);
        open_hdr.extend_from_slice(&3u64.to_le_bytes()); // AFC_FOPEN_WR
        open_hdr.extend_from_slice(remote_path.as_bytes());
        open_hdr.push(0);

        let (op, hdr, _) = self.send_packet(AFC_OP_FILE_OPEN, &open_hdr, &[])?;
        if op != AFC_OP_FILE_OPEN_RES || hdr.len() < 8 {
            Self::status_code(op, &hdr)?;
            return Err("AFC open failed".to_string());
        }
        let handle = u64::from_le_bytes(hdr[0..8].try_into().unwrap());
        let handle_bytes = handle.to_le_bytes();

        let mut buf = vec![0u8; 65536];
        let mut total = 0u64;
        loop {
            let n = file.read(&mut buf).map_err(|e| format!("Read local file: {}", e))?;
            if n == 0 {
                break;
            }
            let (wop, whdr, _) = self.send_packet(AFC_OP_WRITE, &handle_bytes, &buf[..n])?;
            if let Err(e) = Self::status_code(wop, &whdr) {
                let _ = self.send_packet(AFC_OP_FILE_CLOSE, &handle_bytes, &[]);
                return Err(e);
            }
            total += n as u64;
        }

        let (cop, chdr, _) = self.send_packet(AFC_OP_FILE_CLOSE, &handle_bytes, &[])?;
        Self::status_code(cop, &chdr)?;
        Ok(total)
    }
}

fn cstr(ptr: *const c_char) -> Result<String, String> {
    if ptr.is_null() {
        return Err("Null string parameter".to_string());
    }
    unsafe { CStr::from_ptr(ptr) }
        .to_str()
        .map(|s| s.to_string())
        .map_err(|e| format!("Invalid UTF-8 string: {}", e))
}

fn to_c_json(res: Result<JsonValue, String>) -> *mut c_char {
    let val = match res {
        Ok(data) => json!({ "ok": true, "data": data }),
        Err(err) => json!({ "ok": false, "error": err }),
    };
    let s = val.to_string();
    CString::new(s)
        .unwrap_or_else(|_| CString::new("{\"ok\":false,\"error\":\"json null byte\"}").unwrap())
        .into_raw()
}

#[no_mangle]
pub extern "C" fn mwr_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}

#[no_mangle]
pub extern "C" fn mwr_test_connection(ip: *const c_char, pairing_path: *const c_char) -> *mut c_char {
    to_c_json((|| {
        let ip = cstr(ip)?;
        let pairing_path = cstr(pairing_path)?;
        let pair = load_pairing(&pairing_path)?;
        let (mut ld, session_id) = lockdown_start_session(&ip, &pair)?;

        let mut req = plist::Dictionary::new();
        req.insert("Request".into(), plist::Value::String("GetValue".into()));
        send_plist(&mut ld, req)?;
        let resp = recv_plist(&mut ld)?;
        let val = resp.get("Value").and_then(|v| v.as_dictionary());

        let name = val.and_then(|d| d.get("DeviceName")).and_then(|v| v.as_string()).unwrap_or("iOS Device");
        let ios_ver = val.and_then(|d| d.get("ProductVersion")).and_then(|v| v.as_string()).unwrap_or("Unknown");
        let model = val.and_then(|d| d.get("ProductType")).and_then(|v| v.as_string()).unwrap_or("iPhone");

        Ok(json!({
            "device_name": name,
            "ios_version": ios_ver,
            "model": model,
            "udid": pair.udid,
            "session_id": session_id
        }))
    })())
}

#[no_mangle]
pub extern "C" fn mwr_list_apps(ip: *const c_char, pairing_path: *const c_char) -> *mut c_char {
    to_c_json((|| {
        let ip = cstr(ip)?;
        let pairing_path = cstr(pairing_path)?;
        let pair = load_pairing(&pairing_path)?;
        let mut stream = start_service(&ip, &pair, "com.apple.mobile.installation_proxy")?;

        let mut opts = plist::Dictionary::new();
        opts.insert("ApplicationType".into(), plist::Value::String("User".into()));
        opts.insert(
            "ReturnAttributes".into(),
            plist::Value::Array(vec![
                plist::Value::String("CFBundleIdentifier".into()),
                plist::Value::String("CFBundleDisplayName".into()),
                plist::Value::String("CFBundleShortVersionString".into()),
            ]),
        );

        let mut req = plist::Dictionary::new();
        req.insert("Command".into(), plist::Value::String("Browse".into()));
        req.insert("ClientOptions".into(), plist::Value::Dictionary(opts));
        send_plist(&mut stream, req)?;

        let mut apps = Vec::new();
        loop {
            let resp = recv_plist(&mut stream)?;
            if let Some(err) = resp.get("Error").and_then(|v| v.as_string()) {
                return Err(format!("installation_proxy error: {}", err));
            }
            if let Some(list) = resp.get("CurrentList").and_then(|v| v.as_array()) {
                for item in list {
                    if let Some(d) = item.as_dictionary() {
                        let bid = d.get("CFBundleIdentifier").and_then(|v| v.as_string()).unwrap_or("");
                        let name = d.get("CFBundleDisplayName").and_then(|v| v.as_string()).unwrap_or(bid);
                        let ver = d.get("CFBundleShortVersionString").and_then(|v| v.as_string()).unwrap_or("");
                        if !bid.is_empty() {
                            apps.push(json!({
                                "bundle_id": bid,
                                "name": name,
                                "version": ver
                            }));
                        }
                    }
                }
            }
            if resp.get("Status").and_then(|v| v.as_string()) == Some("Complete") {
                break;
            }
        }
        Ok(json!({ "apps": apps }))
    })())
}

#[no_mangle]
pub extern "C" fn mwr_afc_list(
    ip: *const c_char,
    pairing_path: *const c_char,
    bundle_id: *const c_char,
    remote_dir: *const c_char,
) -> *mut c_char {
    to_c_json((|| {
        let ip = cstr(ip)?;
        let pairing_path = cstr(pairing_path)?;
        let bundle_id = cstr(bundle_id)?;
        let remote_dir = cstr(remote_dir)?;
        let pair = load_pairing(&pairing_path)?;
        let mut afc = AfcClient::open_house_arrest(&ip, &pair, &bundle_id)?;
        let entries = afc.read_dir(&remote_dir)?;
        Ok(json!({
            "mode": afc.mode,
            "path": remote_dir,
            "entries": entries
        }))
    })())
}

#[no_mangle]
pub extern "C" fn mwr_afc_inject(
    ip: *const c_char,
    pairing_path: *const c_char,
    bundle_id: *const c_char,
    local_file: *const c_char,
    remote_path: *const c_char,
) -> *mut c_char {
    to_c_json((|| {
        let ip = cstr(ip)?;
        let pairing_path = cstr(pairing_path)?;
        let bundle_id = cstr(bundle_id)?;
        let local_file = cstr(local_file)?;
        let remote_path = cstr(remote_path)?;
        let pair = load_pairing(&pairing_path)?;
        let mut afc = AfcClient::open_house_arrest(&ip, &pair, &bundle_id)?;

        let bak_path = format!("{}.mwr_bak", remote_path);
        let mut backed_up = false;
        if afc.path_exists(&remote_path) && !afc.path_exists(&bak_path) {
            afc.rename_path(&remote_path, &bak_path)?;
            backed_up = true;
        }

        let written = afc.write_file(&remote_path, &local_file)?;
        Ok(json!({
            "mode": afc.mode,
            "remote_path": remote_path,
            "bytes": written,
            "backed_up": backed_up
        }))
    })())
}

#[no_mangle]
pub extern "C" fn mwr_afc_restore(
    ip: *const c_char,
    pairing_path: *const c_char,
    bundle_id: *const c_char,
    remote_path: *const c_char,
) -> *mut c_char {
    to_c_json((|| {
        let ip = cstr(ip)?;
        let pairing_path = cstr(pairing_path)?;
        let bundle_id = cstr(bundle_id)?;
        let remote_path = cstr(remote_path)?;
        let pair = load_pairing(&pairing_path)?;
        let mut afc = AfcClient::open_house_arrest(&ip, &pair, &bundle_id)?;

        let bak_path = format!("{}.mwr_bak", remote_path);
        if !afc.path_exists(&bak_path) {
            return Err(format!("No backup found at {}", bak_path));
        }
        if afc.path_exists(&remote_path) {
            let _ = afc.remove_path(&remote_path);
        }
        afc.rename_path(&bak_path, &remote_path)?;
        Ok(json!({
            "mode": afc.mode,
            "restored": remote_path
        }))
    })())
}