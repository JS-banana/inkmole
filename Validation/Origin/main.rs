use std::io::{self, BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::time::Duration;
use std::{env, fs, thread};

fn main() -> io::Result<()> {
    let [_, path] = &env::args_os().collect::<Vec<_>>()[..] else {
        return Err(io::Error::other("expected one HTML file"));
    };
    let html = fs::read(path)?;
    let listener = TcpListener::bind(("127.0.0.1", 0))?;
    let port = listener.local_addr()?.port().to_string();
    println!("{port}");
    io::stdout().flush()?;

    thread::scope(|scope| {
        for _ in 0..8 {
            scope.spawn(|| {
                while let Ok((socket, _)) = listener.accept() {
                    let _ = serve(&socket, &html, &port);
                }
            });
        }
    });
    Ok(())
}

fn reject(mut socket: &TcpStream) -> io::Result<()> {
    socket.write_all(b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n")
}

fn respond(mut socket: &TcpStream, mime: &str, body: &[u8]) -> io::Result<()> {
    write!(
        socket,
        "HTTP/1.1 200 OK\r\nContent-Type: {mime}; charset=utf-8\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
    )?;
    socket.write_all(body)?;
    socket.flush()
}

fn serve(mut socket: &TcpStream, html: &[u8], port: &str) -> io::Result<()> {
    socket.set_read_timeout(Some(Duration::from_secs(5)))?;
    socket.set_write_timeout(Some(Duration::from_secs(5)))?;
    let mut input = BufReader::new(socket);
    let mut tunneled = false;
    loop {
        let mut headers = input.by_ref().take(16 * 1024).lines();
        let Some(Ok(request)) = headers.next() else {
            return reject(socket);
        };
        let Some((route, "HTTP/1.1" | "HTTP/1.0")) = request.rsplit_once(' ') else {
            return reject(socket);
        };

        let mut length = None;
        loop {
            let Some(Ok(header)) = headers.next() else {
                return reject(socket);
            };
            if header.is_empty() {
                break;
            }
            let Some((name, value)) = header.split_once(':') else {
                return reject(socket);
            };
            if name.eq_ignore_ascii_case("Transfer-Encoding") {
                return reject(socket);
            }
            if name.eq_ignore_ascii_case("Content-Length") {
                let Ok(size) = value.trim().parse::<usize>() else {
                    return reject(socket);
                };
                if length.replace(size).is_some() || size > 64 * 1024 {
                    return reject(socket);
                }
            }
        }

        let size = length.unwrap_or(0);
        if (tunneled && route != "GET /route") || (size != 0 && route != "POST /chat") {
            return reject(socket);
        }
        match route {
            "GET /route" | "GET http://amberkeeper.invalid/route" => {
                return respond(socket, "text/plain", port.as_bytes());
            }
            "CONNECT amberkeeper.invalid:80" => {
                // A second local request on this socket, never an outbound connection.
                socket.write_all(b"HTTP/1.1 200 Connection Established\r\n\r\n")?;
                socket.flush()?;
                tunneled = true;
            }
            "POST /chat" if size > 0 => {
                let mut body = vec![0; size];
                input.read_exact(&mut body)?;
                let Ok(text) = std::str::from_utf8(&body) else {
                    return reject(socket);
                };
                // Keep each line in the same SSE event, including pretty-printed JSON.
                let data = text
                    .replace("\r\n", "\n")
                    .replace('\r', "\n")
                    .replace('\n', "\ndata: ");
                let event = format!("data: {data}\n\n");
                respond(socket, "text/event-stream", event.as_bytes())?;
                thread::sleep(Duration::from_millis(200));
                socket.write_all(
                    "event: answer\ndata: 这是来自 Rust 的独立回复。\n\ndata: [DONE]\n\n"
                        .as_bytes(),
                )?;
                return socket.flush();
            }
            _ if route == "GET /" || route.starts_with("GET /?") => {
                return respond(socket, "text/html", html);
            }
            _ => return reject(socket),
        }
    }
}
