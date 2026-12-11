import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'config.dart';

void main() => runApp(const StudioApp());

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'Digital Product AI Studio', debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E6548)), useMaterial3: true),
    home: const DashboardPage(),
  );
}

class DashboardPage extends StatefulWidget { const DashboardPage({super.key}); @override State<DashboardPage> createState()=>_DashboardPageState(); }
class _DashboardPageState extends State<DashboardPage> {
  List<dynamic> projects=[]; bool loading=true; String? error;
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async {
    setState(()=>{loading=true,error=null});
    try { final r=await http.get(Uri.parse('${AppConfig.apiBaseUrl}/projects')).timeout(const Duration(seconds:12)); if(r.statusCode!=200) throw Exception(r.body); projects=jsonDecode(r.body) as List<dynamic>; }
    catch(e){error='Backend connect nahi ho raha. Server start karein aur API URL check karein. ($e)';}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> createProject() async {
    final name=TextEditingController(); final audience=TextEditingController(); String market='USA',type='printable';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(
      title:const Text('New product research'), content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Product idea / working title')),
        TextField(controller:audience,decoration:const InputDecoration(labelText:'Target buyer (optional)')),
        const SizedBox(height:12), DropdownButtonFormField<String>(value:market,decoration:const InputDecoration(labelText:'Market'),items:['USA','UK','Both'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v)=>setD(()=>market=v??'USA')),
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'Product type'),items:['ebook','printable','planner','workbook','bundle'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v)=>setD(()=>type=v??'printable')),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Create'))])));
    if(ok!=true||name.text.trim().length<2)return;
    try { final r=await http.post(Uri.parse('${AppConfig.apiBaseUrl}/projects'),headers:{'Content-Type':'application/json'},body:jsonEncode({'name':name.text.trim(),'market':market,'product_type':type,'audience':audience.text.trim()})); if(r.statusCode>=300)throw Exception(r.body); await refresh(); }
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not create project: $e')));}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Digital Product AI Studio'),actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:createProject,icon:const Icon(Icons.add),label:const Text('New research')),
    body:RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
      Card(color:Theme.of(context).colorScheme.primaryContainer,child:const Padding(padding:EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Research. Approve. Create.' ,style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),SizedBox(height:6),Text('Find product opportunities, review the evidence, approve the brief, then create your downloadable product.')]))),
      const SizedBox(height:16), const Text('Your projects',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      if(loading) const Padding(padding:EdgeInsets.all(30),child:Center(child:CircularProgressIndicator())),
      if(error!=null) Card(child:Padding(padding:const EdgeInsets.all(16),child:Text(error!))),
      if(!loading&&error==null&&projects.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:30),child:Center(child:Text('No projects yet. Start with New research.'))),
      ...projects.map((p)=>Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.auto_awesome)),title:Text(p['name']??'Untitled'),subtitle:Text('${p['market']} • ${p['product_type']} • ${p['status']}'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ProjectPage(id:p['id'] as int))).then((_)=>refresh())))),
      const SizedBox(height:90),
    ])),
  );
}

class ProjectPage extends StatefulWidget { final int id; const ProjectPage({super.key,required this.id}); @override State<ProjectPage> createState()=>_ProjectPageState(); }
class _ProjectPageState extends State<ProjectPage>{ Map<String,dynamic>? project; bool loading=true; String? error;
  final url=TextEditingController(),title=TextEditingController(),notes=TextEditingController(),demand=TextEditingController(),competition=TextEditingController();
  final problem=TextEditingController(),buyer=TextEditingController(),difference=TextEditingController(),price=TextEditingController();
  Future<void> load()async{try{final r=await http.get(Uri.parse('${AppConfig.apiBaseUrl}/projects/${widget.id}'));if(r.statusCode!=200)throw Exception(r.body);project=jsonDecode(r.body);}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
  @override void initState(){super.initState();load();}
  Future<void> post(String path,Map<String,dynamic> body)async{final r=await http.post(Uri.parse('${AppConfig.apiBaseUrl}/projects/${widget.id}/$path'),headers:{'Content-Type':'application/json'},body:jsonEncode(body));if(r.statusCode>=300)throw Exception(jsonDecode(r.body)['detail']??r.body);await load();}
  Future<void> action(Future<void> Function() fn)async{try{await fn();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Saved')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  @override Widget build(BuildContext context){if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator())); if(project==null)return Scaffold(appBar:AppBar(),body:Center(child:Text(error??'Project unavailable')));final status=project!['status'];return Scaffold(appBar:AppBar(title:Text(project!['name'])),body:ListView(padding:const EdgeInsets.all(16),children:[
    Chip(label:Text('Status: $status')),
    const Text('1. Add real research evidence',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    const Text('Paste a source URL you checked. Record observed facts; the app does not invent demand or competitor numbers.'),
    TextField(controller:url,decoration:const InputDecoration(labelText:'Source URL (https://...)')),
    TextField(controller:title,decoration:const InputDecoration(labelText:'Source title')),
    TextField(controller:notes,decoration:const InputDecoration(labelText:'What did you observe?',),maxLines:3),
    TextField(controller:demand,decoration:const InputDecoration(labelText:'Demand signal (observed)')),
    TextField(controller:competition,decoration:const InputDecoration(labelText:'Competition signal (observed)')),
    FilledButton(onPressed:()=>action(()=>post('evidence',{'source_url':url.text,'source_title':title.text,'notes':notes.text,'demand_signal':demand.text,'competition_signal':competition.text})),child:const Text('Save evidence')),
    const Divider(height:32),const Text('2. Product brief',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    TextField(controller:problem,decoration:const InputDecoration(labelText:'Buyer problem'),maxLines:2),TextField(controller:buyer,decoration:const InputDecoration(labelText:'Target buyer')),TextField(controller:difference,decoration:const InputDecoration(labelText:'How will this product be different?'),maxLines:2),TextField(controller:price,decoration:const InputDecoration(labelText:'Price hypothesis (optional)')),
    FilledButton(onPressed:()=>action(()=>post('brief',{'problem':problem.text,'buyer':buyer.text,'differentiation':difference.text,'price_hypothesis':price.text})),child:const Text('Save brief for approval')),
    if(status=='awaiting_approval') ...[const Divider(height:32),const Text('3. Review and approve',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Text(project!['brief']??''),FilledButton(onPressed:()=>action(()=>post('approval',{'approved':true})),child:const Text('Approve product brief')),TextButton(onPressed:()=>action(()=>post('approval',{'approved':false})),child:const Text('Decline and return to research'))],
    if(status=='approved') ...[const Divider(height:32),const Text('4. Create product draft',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const Text('Requires your own OpenAI API key configured on the backend. Evidence must be saved first.'),FilledButton(onPressed:()=>action(()=>post('generate-draft',{})),child:const Text('Generate AI draft'))],
    if(status=='draft_ready'||status=='exported') ...[const Divider(height:32),const Text('Product draft',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),SelectableText(project!['draft']??''),FilledButton(onPressed:()=>action(()async{final base=Uri.parse('${AppConfig.apiBaseUrl}/projects/${widget.id}/export/pdf?size=letter');final r=await http.get(base);if(r.statusCode>=300)throw Exception(r.body);final data=jsonDecode(r.body);final download=Uri.parse('${AppConfig.apiBaseUrl}${data['download_url']}');if(!await launchUrl(download,mode:LaunchMode.externalApplication))throw Exception('Could not open PDF download link');}),child:const Text('Export & download PDF (US Letter)'))],
    const SizedBox(height:30),
  ]));}
}
