import Foundation
import AppKit
umask(0o077)
var args=Array(CommandLine.arguments.dropFirst())
if args == ["--help"] || args == ["-h"] {args=["help"]}
if let path=ProcessInfo.processInfo.environment["VLOG_LIBRARY_HOME"], !path.isEmpty, !path.hasPrefix("/"), !args.contains("--library") {
    FileHandle.standardError.write(Data("VLOG_LIBRARY_HOME 需要绝对路径。\n".utf8))
    exit(2)
}
if let k=args.firstIndex(of:"--library"),
   k+1>=args.count || args[k+1].isEmpty || args[k+1].hasPrefix("--") || args.filter({$0=="--library"}).count>1 {
    FileHandle.standardError.write(Data("请指定一个有效的 --library 路径。\n".utf8))
    exit(2)
}
var root=Library.home
if let k=args.firstIndex(of:"--library"),k+1<args.count{root=URL(fileURLWithPath:args[k+1])}
let resources=Bundle.main.resourceURL ?? URL(fileURLWithPath:files.currentDirectoryPath)
if let verb=args.first,!verb.hasPrefix("-"){
    do{try commandLine(args,root:root,script:resources.child("render.py"))}
    catch{FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}else{
    let app=NSApplication.shared
    app.setActivationPolicy(.regular)
    do{
        let host=try Host(Library(root:root),resources)
        app.delegate=host
        withExtendedLifetime(host){app.run()}
    }catch{
        let alert=NSAlert(error:error)
        alert.runModal();exit(1)
    }
}
