import 'dart:io';
import '../lib/link.dart';
Future<void> main(List<String> args)async{
 final dir=await Directory.systemTemp.createTemp('air-probe');
 final tester=LinkService(dir,dir.path,'AirDrop Test',49899);
 await tester.start(discover:false);
 try{
 final peer=Peer('127.0.0.1','','',int.parse(args.first));
 final c=tester.client(peer,probe:true);
 final info=await tester.post(peer,c,'/hello',{});
 c.close(force:true);
 if(!valid.hasMatch(info['id']))throw StateError('Unexpected server');
 print('TLS OK '+info['name']+' '+code(info['id']));
 if(args.length>1){
 tester.ask=(title,message)async{print(message);return true;};
 tester.alert=print;
 final remote=await tester.connect(peer.ip,number:peer.service,pin:info['id']);
 final src=File('logo.png');
 final job=Job('AirTest/Логотип.png',await src.length(),remote,true,src.path);
 await tester.send(job);
 if(job.state!='Готово')throw StateError('Send failed');
 print(job.sum);
 }
 }finally{await tester.close();await dir.delete(recursive:true);}
}
