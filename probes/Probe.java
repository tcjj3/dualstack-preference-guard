import java.net.*;
public class Probe {
  public static void main(String[] args) throws Exception {
    String host = args.length > 0 ? args[0] : "ip.sb";
    int port = args.length > 1 ? Integer.parseInt(args[1]) : 443;
    Socket s = new Socket();
    s.connect(new InetSocketAddress(host, port), 8000);
    System.out.println(s.getInetAddress().getHostAddress());
    s.close();
  }
}
