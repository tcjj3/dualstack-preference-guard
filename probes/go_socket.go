package main
import ("fmt"; "net"; "os"; "time")
func main(){
 h:="ip.sb"; p:="443"; if len(os.Args)>1 {h=os.Args[1]}; if len(os.Args)>2 {p=os.Args[2]}
 d:=net.Dialer{Timeout:8*time.Second}; c,err:=d.Dial("tcp", net.JoinHostPort(h,p)); if err!=nil {fmt.Fprintln(os.Stderr,err); os.Exit(2)}; defer c.Close()
 host,_,err:=net.SplitHostPort(c.RemoteAddr().String()); if err!=nil {fmt.Println(c.RemoteAddr().String())} else {fmt.Println(host)}
}
