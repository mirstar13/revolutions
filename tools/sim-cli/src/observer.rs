//! Trusted local observer with an in-memory campaign and read-only source save.
use crate::inspector;
use serde_json::{Value, json};
use sim_core::{Result, World};
use std::{
    io::{Read, Write},
    net::{Ipv4Addr, SocketAddrV4, TcpListener, TcpStream},
    time::{Duration, Instant},
};

const MAX_REQUEST: usize = 8192;
const MAX_BODY: usize = 1024;

struct Observer {
    world: World,
    last_step_ms: Option<f64>,
}

struct Request {
    method: String,
    path: String,
    host: String,
    origin: Option<String>,
    body: Vec<u8>,
}

pub fn serve(world: World, port: u16) -> Result<()> {
    let listener = TcpListener::bind(SocketAddrV4::new(Ipv4Addr::LOCALHOST, port))
        .map_err(|error| format!("bind local observer: {error}"))?;
    let address = listener
        .local_addr()
        .map_err(|error| error.to_string())?
        .to_string();
    let mut observer = Observer {
        world,
        last_step_ms: None,
    };
    println!("http://{address}");
    std::io::stdout()
        .flush()
        .map_err(|error| error.to_string())?;
    for connection in listener.incoming() {
        let mut connection = connection.map_err(|error| error.to_string())?;
        let timeout = Some(Duration::from_secs(3));
        if connection.set_read_timeout(timeout).is_err()
            || connection.set_write_timeout(timeout).is_err()
        {
            continue;
        }
        let response = match request(&mut connection) {
            Ok(request) => observer.respond(&address, request),
            Err(error) => Response::json("400 Bad Request", json!({"error": error})),
        };
        // A browser can close a tab without affecting the observer.
        let _ = response.write(&mut connection);
    }
    Ok(())
}

impl Observer {
    fn status(&self) -> Value {
        json!({
            "day": self.world.tick(),
            "seed": self.world.seed().to_string(),
            "events": self.world.events().len(),
            "commands": self.world.next_command_id() - 1,
            "journal_buffer_bytes": self.world.developer_journal_buffer_bytes(),
            "step_ms": self.last_step_ms,
        })
    }

    fn respond(&mut self, address: &str, request: Request) -> Response {
        if request.host != address {
            return Response::json(
                "403 Forbidden",
                json!({"error": "Open the printed loopback address"}),
            );
        }
        let allowed_origin = format!("http://{address}");
        match (request.method.as_str(), request.path.as_str()) {
            ("GET", "/") => Response::html(include_str!("inspector/live.html").into()),
            ("GET", "/report") => match inspector::render(&self.world) {
                Ok(page) => Response::html(page),
                Err(error) => Response::json("500 Internal Server Error", json!({"error": error})),
            },
            ("GET", "/status") => Response::json("200 OK", self.status()),
            ("POST", "/control") if request.origin.as_deref() == Some(allowed_origin.as_str()) => {
                match self.control(&request.body) {
                    Ok(()) => Response::json("200 OK", self.status()),
                    Err(error) => Response::json("400 Bad Request", json!({"error": error})),
                }
            }
            ("POST", "/control") => Response::json(
                "403 Forbidden",
                json!({"error": "Use the local observer controls"}),
            ),
            _ => Response::json("404 Not Found", json!({"error": "Unknown observer route"})),
        }
    }

    fn control(&mut self, bytes: &[u8]) -> Result<()> {
        let action: Value = serde_json::from_slice(bytes).map_err(|_| "invalid observer action")?;
        match action["action"].as_str() {
            Some("advance") => {
                let days = action["days"]
                    .as_u64()
                    .filter(|days| (1..=30).contains(days))
                    .ok_or("advance between 1 and 30 days")?;
                let start = Instant::now();
                self.world.advance(days)?;
                self.last_step_ms = Some(start.elapsed().as_secs_f64() * 1000.0);
            }
            Some("reseed") => {
                let seed = action["seed"]
                    .as_str()
                    .and_then(|value| value.parse::<u64>().ok())
                    .ok_or("enter an unsigned integer seed")?;
                self.world = self.world.developer_reseed(seed)?;
                self.last_step_ms = None;
            }
            _ => return Err("unknown observer action".into()),
        }
        Ok(())
    }
}

fn request(connection: &mut TcpStream) -> Result<Request> {
    let mut bytes = Vec::new();
    let mut block = [0; 1024];
    let end = loop {
        let size = connection
            .read(&mut block)
            .map_err(|_| "could not read request")?;
        if size == 0 {
            return Err("incomplete request".into());
        }
        bytes.extend_from_slice(&block[..size]);
        if let Some(end) = bytes.windows(4).position(|window| window == b"\r\n\r\n")
            && end <= MAX_REQUEST
        {
            break end;
        }
        if bytes.len() > MAX_REQUEST {
            return Err("request headers are too large".into());
        }
    };
    let headers = std::str::from_utf8(&bytes[..end]).map_err(|_| "invalid request headers")?;
    let mut lines = headers.lines();
    let mut line = lines
        .next()
        .ok_or("missing request line")?
        .split_whitespace();
    let method = line.next().ok_or("missing request method")?.to_string();
    let path = line
        .next()
        .ok_or("missing request path")?
        .split('?')
        .next()
        .unwrap_or_default()
        .to_string();
    let mut host = String::new();
    let mut origin = None;
    let mut body_length = 0;
    for line in lines {
        let (key, value) = line.split_once(':').ok_or("invalid request header")?;
        let value = value.trim();
        if key.eq_ignore_ascii_case("host") {
            host = value.into();
        }
        if key.eq_ignore_ascii_case("origin") {
            origin = Some(value.into());
        }
        if key.eq_ignore_ascii_case("content-length") {
            body_length = value
                .parse::<usize>()
                .map_err(|_| "invalid content length")?;
        }
        if key.eq_ignore_ascii_case("transfer-encoding") {
            return Err("unsupported request encoding".into());
        }
    }
    if body_length > MAX_BODY {
        return Err("request body is too large".into());
    }
    let mut body = bytes.split_off(end + 4);
    if body.len() < body_length {
        let received = body.len();
        body.resize(body_length, 0);
        connection
            .read_exact(&mut body[received..])
            .map_err(|_| "incomplete request body")?;
    }
    body.truncate(body_length);
    Ok(Request {
        method,
        path,
        host,
        origin,
        body,
    })
}

struct Response {
    status: &'static str,
    mime: &'static str,
    body: String,
}

impl Response {
    fn html(body: String) -> Self {
        Self {
            status: "200 OK",
            mime: "text/html; charset=utf-8",
            body,
        }
    }

    fn json(status: &'static str, body: Value) -> Self {
        Self {
            status,
            mime: "application/json",
            body: body.to_string(),
        }
    }

    fn write(self, connection: &mut TcpStream) -> std::io::Result<()> {
        write!(
            connection,
            "HTTP/1.1 {}\r\nContent-Type: {}\r\nContent-Length: {}\r\nCache-Control: no-store\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\n\r\n",
            self.status,
            self.mime,
            self.body.len()
        )?;
        connection.write_all(self.body.as_bytes())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn observer_advances_and_reseeds_only_through_its_local_controls() {
        let scenario =
            sim_core::Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
                .unwrap();
        let world = World::new(scenario.clone(), 42).unwrap();
        let mut observer = Observer {
            world,
            last_step_ms: None,
        };
        let foreign = Request {
            method: "POST".into(),
            path: "/control".into(),
            host: "127.0.0.1:42".into(),
            origin: Some("https://example.invalid".into()),
            body: br#"{"action":"advance","days":1}"#.to_vec(),
        };
        assert_eq!(
            observer.respond("127.0.0.1:42", foreign).status,
            "403 Forbidden"
        );
        assert_eq!(observer.world.tick(), 0);
        observer
            .control(br#"{"action":"advance","days":3}"#)
            .unwrap();
        assert_eq!(observer.world.tick(), 3);
        assert!(observer.last_step_ms.is_some());
        assert!(observer.world.developer_journal_buffer_bytes() > 0);
        let before = observer.world.digest().unwrap();
        assert!(
            observer
                .control(br#"{"action":"advance","days":31}"#)
                .is_err()
        );
        assert_eq!(observer.world.digest().unwrap(), before);
        observer
            .control(br#"{"action":"reseed","seed":"18446744073709551615"}"#)
            .unwrap();
        assert_eq!(observer.world, World::new(scenario, u64::MAX).unwrap());
        assert_eq!(observer.status()["seed"], u64::MAX.to_string());
    }
}
