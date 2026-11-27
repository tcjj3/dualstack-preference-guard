use std::{env,net::{TcpStream,ToSocketAddrs},time::Duration};
fn main(){
 let host=env::args().nth(1).unwrap_or_else(||"ip.sb".into()); let port:u16=env::args().nth(2).and_then(|s|s.parse().ok()).unwrap_or(443);
 let addrs:Vec<_>=(host.as_str(),port).to_socket_addrs().unwrap().collect();
 for a in addrs { if let Ok(s)=TcpStream::connect_timeout(&a,Duration::from_secs(8)){ println!("{}",s.peer_addr().unwrap().ip()); return; } }
 std::process::exit(2);
}
