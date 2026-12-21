import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );
  runApp(const StudioApp());
}


Future<Map<String, String>> studioAuthHeaders({bool json = false}) async {
  final session = Supabase.instance.client.auth.currentSession;
  if (session == null) {
    throw Exception('Login required. Please sign in first.');
  }
  return {
    'Authorization': 'Bearer ${session.accessToken}',
    if (json) 'Content-Type': 'application/json',
  };
}

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'Digital Product AI Studio', debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E6548)), useMaterial3: true),
    home: const AuthGate(),
  );
}


class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _checking = true;
  bool _checkingOwner = false;
  bool _allowed = false;
  String? _error;
  late final StreamSubscription<AuthState> _authSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      _verifyOwner();
    });
    _verifyOwner();
  }

  Future<void> _verifyOwner() async {
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;

    if (session == null) {
      if (mounted) {
        setState(() {
          _checking = false;
          _allowed = false;
        });
      }
      return;
    }

    if (_checkingOwner) return;
    _checkingOwner = true;
    if (mounted) setState(() => _checking = true);

    try {
      final response = await http.get(
        Uri.parse('${AppConfig.apiBaseUrl}/auth/me'),
        headers: {'Authorization': 'Bearer ${session.accessToken}'},
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['is_owner'] == true) {
          if (mounted) {
            setState(() {
              _allowed = true;
              _error = null;
            });
          }
        } else {
          await client.auth.signOut();
          if (mounted) {
            setState(() {
              _allowed = false;
              _error = 'This app is private. Owner account only.';
            });
          }
        }
      } else if (response.statusCode == 401 ||
          response.statusCode == 403) {
        await client.auth.signOut();
        if (mounted) {
          setState(() {
            _allowed = false;
            _error = 'Login expired or owner access was denied.';
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _allowed = false;
            _error = 'Owner verification failed: ${response.statusCode}';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _allowed = false;
          _error = 'Owner verification could not connect: $e';
        });
      }
    } finally {
      _checkingOwner = false;
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (Supabase.instance.client.auth.currentSession == null) {
      return LoginPage(error: _error);
    }

    if (_allowed) return const DashboardPage();

    return Scaffold(
      appBar: AppBar(title: const Text('Digital Empire - Private Access')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 52),
              const SizedBox(height: 16),
              Text(_error ?? 'Owner access verification required.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _verifyOwner,
                child: const Text('Retry verification'),
              ),
              TextButton(
                onPressed: () => Supabase.instance.client.auth.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.error});

  final String? error;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _busy = false;
  String? _loginError;

  Future<void> _googleLogin() async {
    setState(() {
      _busy = true;
      _loginError = null;
    });

    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: AppConfig.authRedirectUrl,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    } catch (e) {
      if (mounted) setState(() => _loginError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = _loginError ?? widget.error;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      'Digital Empire',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('Digital Product AI Studio'),
                    const SizedBox(height: 24),
                    if (message != null) ...[
                      Text(message, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _googleLogin,
                        icon: const Icon(Icons.login),
                        label: Text(
                          _busy ? 'Connecting...' : 'Continue with Google',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Private access. Only the authorized owner account is allowed.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


class DashboardPage extends StatefulWidget { const DashboardPage({super.key}); @override State<DashboardPage> createState()=>_DashboardPageState(); }
class _DashboardPageState extends State<DashboardPage> {
  List<dynamic> projects=[]; bool loading=true; String? error;
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async {
    setState(()=>{loading=true,error=null});
    try { final r=await http.get(Uri.parse('${AppConfig.apiBaseUrl}/projects'), headers: await studioAuthHeaders()).timeout(const Duration(seconds:12)); if(r.statusCode!=200) throw Exception(r.body); projects=jsonDecode(r.body) as List<dynamic>; }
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
    try { final r=await http.post(Uri.parse('${AppConfig.apiBaseUrl}/projects'),headers:await studioAuthHeaders(json:true),body:jsonEncode({'name':name.text.trim(),'market':market,'product_type':type,'audience':audience.text.trim()})); if(r.statusCode>=300)throw Exception(r.body); await refresh(); }
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not create project: $e')));}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Digital Product AI Studio'),actions:[
      PopupMenuButton<String>(
        tooltip: 'More options',
        onSelected: (value) {
          if (value == 'ai_chat') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const AIChatPage()));
          }
          if (value == 'guided') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatPage())).then((_) => refresh());
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'ai_chat', child: ListTile(
            leading: Icon(Icons.auto_awesome), title: Text('AI Chat'))),
          PopupMenuItem(value: 'guided', child: ListTile(
            leading: Icon(Icons.playlist_add_check), title: Text('Guided Project Setup'))),
        ],
      ),
      IconButton(
        tooltip:'Chat with Studio',
        onPressed:()=>Navigator.push(
          context,
          MaterialPageRoute(builder:(_)=>const ChatPage())
        ).then((_)=>refresh()),
        icon:const Icon(Icons.chat)
      ),
      IconButton(onPressed:refresh,icon:const Icon(Icons.refresh)),
      IconButton(
        tooltip: 'Sign out',
        onPressed: () async {
          await Supabase.instance.client.auth.signOut();
        },
        icon: const Icon(Icons.logout),
      )
    ]),
    floatingActionButton:FloatingActionButton.extended(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ChatPage()),
      ).then((_) => refresh()),
      icon: const Icon(Icons.chat),
      label: const Text('Start with Chat'),
    ),
    body:RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
      Card(color:Theme.of(context).colorScheme.primaryContainer,child:const Padding(padding:EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Research. Approve. Create.' ,style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),SizedBox(height:6),Text('Find product opportunities, review the evidence, approve the brief, then create your downloadable product.')]))),
      Card(
  child: Column(
    children: [
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.travel_explore)),
        title: const Text('AI Product Hunter'),
        subtitle: const Text('Explore product opportunities in USA and UK'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProductHunterPage()),
        ),
      ),
      const Divider(height: 1),
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.menu_book)),
        title: const Text('AI eBook Creator'),
        subtitle: const Text('Create an eBook and download its PDF'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EbookCreatorPage()),
        ),
      ),
    ],
  ),
),
const SizedBox(height: 16),
const Text('Your projects',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      if(loading) const Padding(padding:EdgeInsets.all(30),child:Center(child:CircularProgressIndicator())),
      if(error!=null) Card(child:Padding(padding:const EdgeInsets.all(16),child:Text(error!))),
      if(!loading&&error==null&&projects.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:30),child:Center(child:Text('No projects yet. Start with New research.'))),
      ...projects.map((p)=>Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.auto_awesome)),title:Text(p['name']??'Untitled'),subtitle:Text('${p['market']} • ${p['product_type']} • ${p['status']}'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ProjectPage(id:p['id'] as int))).then((_)=>refresh())))),
      const SizedBox(height:90),
    ])),
  );
}



class ProductHunterPage extends StatefulWidget {
  const ProductHunterPage({super.key});

  @override
  State<ProductHunterPage> createState() => _ProductHunterPageState();
}

class _ProductHunterPageState extends State<ProductHunterPage> {
  final niche = TextEditingController();
  final audience = TextEditingController(text: 'All ages');
  String market = 'USA and UK';
  int count = 5;
  bool busy = false;
  Map<String, dynamic>? result;
  String? error;

  @override
  void dispose() {
    niche.dispose();
    audience.dispose();
    super.dispose();
  }

  Future<void> research() async {
    if (niche.text.trim().length < 2) {
      setState(() => error = 'Please enter a niche or product category.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
      result = null;
    });

    try {
      final response = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/product-hunt'),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({
          'niche': niche.text.trim(),
          'market': market,
          'audience': audience.text.trim().isEmpty
              ? 'All ages'
              : audience.text.trim(),
          'count': count,
          'budget': 'Zero budget',
        }),
      ).timeout(const Duration(seconds: 180));

      if (response.statusCode >= 300) {
        throw Exception(response.body);
      }

      final data = jsonDecode(response.body);
      if (data is! Map) throw Exception('Invalid research response.');

      if (mounted) {
        setState(() => result = Map<String, dynamic>.from(data));
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Research failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget resultText(String heading, dynamic value) {
    if (value == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(heading,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SelectableText(
              value is String
                  ? value
                  : const JsonEncoder.withIndent('  ').convert(value),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ideas = result?['ideas'];

    return Scaffold(
      appBar: AppBar(title: const Text('AI Product Hunter')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Discover digital product opportunities',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: niche,
            decoration: const InputDecoration(
              labelText: 'Niche / product category',
              hintText: 'Example: Christmas activity printables',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: audience,
            decoration: const InputDecoration(
              labelText: 'Target audience',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: market,
            decoration: const InputDecoration(
              labelText: 'Target market',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'USA and UK', child: Text('USA + UK')),
              DropdownMenuItem(value: 'USA', child: Text('USA')),
              DropdownMenuItem(value: 'UK', child: Text('UK')),
            ],
            onChanged: (v) => setState(() => market = v ?? 'USA and UK'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: count,
            decoration: const InputDecoration(
              labelText: 'Number of product ideas',
              border: OutlineInputBorder(),
            ),
            items: [3, 5, 7, 10]
                .map((v) => DropdownMenuItem(value: v, child: Text('$v ideas')))
                .toList(),
            onChanged: (v) => setState(() => count = v ?? 5),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : research,
            icon: const Icon(Icons.search),
            label: Text(busy ? 'Researching...' : 'Find Product Opportunities'),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(error!),
              ),
            ),
          if (result != null) ...[
            const SizedBox(height: 18),
            const Text(
              'Research results',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            resultText('Market overview', result!['market_overview']),
            if (ideas is List)
              ...ideas.asMap().entries.map((entry) {
                final idea = entry.value;
                if (idea is! Map) return const SizedBox.shrink();
                return Card(
                  child: ExpansionTile(
                    leading: CircleAvatar(child: Text('${entry.key + 1}')),
                    title: Text('${idea['name'] ?? 'Product idea'}'),
                    subtitle: Text('${idea['product_type'] ?? ''}'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: SelectableText(
                          const JsonEncoder.withIndent('  ').convert(idea),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            resultText('Research method', result!['research_method']),
            resultText(
              'Validation checklist',
              result!['validation_checklist'],
            ),
            resultText('Research notice', result!['research_notice']),
          ],
        ],
      ),
    );
  }
}

class EbookCreatorPage extends StatefulWidget {
  const EbookCreatorPage({super.key});

  @override
  State<EbookCreatorPage> createState() => _EbookCreatorPageState();
}

class _EbookCreatorPageState extends State<EbookCreatorPage> {
  final title = TextEditingController();
  final topic = TextEditingController();
  final audience = TextEditingController(text: 'General readers');
  final language = TextEditingController(text: 'English');

  int chapters = 8;
  bool busy = false;
  Map<String, dynamic>? result;
  String? error;

  @override
  void dispose() {
    title.dispose();
    topic.dispose();
    audience.dispose();
    language.dispose();
    super.dispose();
  }

  Future<void> createEbook() async {
    if (title.text.trim().length < 2 || topic.text.trim().length < 5) {
      setState(() => error = 'Enter a title and a topic of at least 5 characters.');
      return;
    }

    if (language.text.trim().isEmpty) {
      setState(() => error = 'Please enter the product language.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
      result = null;
    });

    try {
      final response = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/ebook'),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({
          'title': title.text.trim(),
          'topic': topic.text.trim(),
          'audience': audience.text.trim().isEmpty
              ? 'General readers'
              : audience.text.trim(),
          'language': language.text.trim(),
          'chapters': chapters,
        }),
      ).timeout(const Duration(seconds: 300));

      if (response.statusCode >= 300) {
        throw Exception(response.body);
      }

      final data = jsonDecode(response.body);
      if (data is! Map) throw Exception('Invalid eBook response.');

      if (mounted) {
        setState(() => result = Map<String, dynamic>.from(data));
      }
    } catch (e) {
      if (mounted) setState(() => error = 'eBook creation failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> downloadEbook() async {
    final ebookId = result?['ebook_id']?.toString();
    final downloadPath = result?['pdf']?.toString();

    if (ebookId == null ||
        !RegExp(r'^[a-f0-9]{12}$').hasMatch(ebookId) ||
        downloadPath == null ||
        !downloadPath.startsWith('/studio/ebooks/')) {
      throw Exception('Invalid eBook download information.');
    }

    final response = await http.get(
      Uri.parse('${AppConfig.apiBaseUrl}$downloadPath'),
      headers: await studioAuthHeaders(),
    ).timeout(const Duration(seconds: 120));

    if (response.statusCode != 200) {
      throw Exception('PDF download failed: ${response.statusCode}');
    }

    final directory = await getApplicationDocumentsDirectory();
    final file = File(
      '${directory.path}/Digital_Product_eBook_$ebookId.pdf',
    );

    await file.writeAsBytes(response.bodyBytes, flush: true);

    final opened = await OpenFilex.open(file.path);
    if (opened.type != ResultType.done) {
      throw Exception('PDF saved, but could not open: ${opened.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI eBook Creator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Create your digital eBook',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: title,
            decoration: const InputDecoration(
              labelText: 'eBook title',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: topic,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Topic and detailed instructions',
              hintText: 'Describe what the eBook should teach or contain...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: audience,
            decoration: const InputDecoration(
              labelText: 'Target audience',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: language,
            decoration: const InputDecoration(
              labelText: 'Product language',
              hintText: 'English, Urdu, Sindhi, Arabic...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: chapters,
            decoration: const InputDecoration(
              labelText: 'Number of chapters',
              border: OutlineInputBorder(),
            ),
            items: List.generate(13, (i) => i + 3)
                .map((v) => DropdownMenuItem(
                      value: v,
                      child: Text('$v chapters'),
                    ))
                .toList(),
            onChanged: (v) => setState(() => chapters = v ?? 8),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : createEbook,
            icon: const Icon(Icons.auto_awesome),
            label: Text(busy ? 'Creating eBook...' : 'Generate eBook'),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 10),
                  Text('AI is writing and preparing your eBook PDF.'),
                ],
              ),
            ),
          if (error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(error!),
              ),
            ),
          if (result != null) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_outline, size: 32),
                    const SizedBox(height: 8),
                    const Text(
                      'eBook generated',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText('${result!['title']}'),
                    Text('Chapters: ${result!['chapters']}'),
                    Text('Generation: ${result!['generation_mode']}'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              setState(() => busy = true);
                              try {
                                await downloadEbook();
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$e')),
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            },
                      icon: const Icon(Icons.download),
                      label: const Text('Download & Open PDF'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${result!['message'] ?? 'Review your eBook before publishing.'}',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}


class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();
  final promptController = TextEditingController();
  final scrollController = ScrollController();

  final List<Map<String, String>> messages = [];
  Map<String, dynamic> chatContext = {};
  List<String> choices = [];

  String step = 'start';
  bool busy = false;
  bool readyForReview = false;
  bool finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      sendMessage('start', initial: true);
    });
  }

  @override
  void dispose() {
    controller.dispose();
    promptController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void addMessage(String text, String sender) {
    messages.add({'text': text, 'sender': sender});
  }

  Future<void> sendMessage(String message, {bool initial = false}) async {
    if (busy || finished) return;

    final text = message.trim();
    if (!initial && text.isEmpty) return;

    setState(() {
      busy = true;
      choices = [];
      if (!initial) addMessage(text, 'user');
      controller.clear();
    });

    try {
      final response = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/chat'),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({
          'step': step,
          'message': text,
          'context': {
            ...chatContext,
            'custom_instructions': promptController.text.trim(),
          },
        }),
      ).timeout(const Duration(seconds: 180));

      if (response.statusCode >= 300) {
        throw Exception(response.body);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      chatContext = Map<String, dynamic>.from(
        data['context'] ?? chatContext,
      );

      if (data['reply'] != null) {
        addMessage(data['reply'].toString(), 'assistant');
      }

      step = data['next_step']?.toString() ?? step;
      choices = (data['choices'] as List? ?? [])
          .map((item) => item.toString())
          .toList();

      readyForReview = data['ready_for_review'] == true;

      if (data['cancelled'] == true) {
        finished = true;
        addMessage('Project create nahi hua. Aap jab chahein dobara shuru kar sakte hain.', 'assistant');
      }

      if (data['approved'] == true) {
        final payload = Map<String, dynamic>.from(
          data['project_payload'] ?? {},
        );

        final createResponse = await http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/projects'),
          headers: await studioAuthHeaders(json: true),
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 30));

        if (createResponse.statusCode >= 300) {
          throw Exception('Project create nahi hua: ${createResponse.body}');
        }

        finished = true;
        addMessage(
          'Project successfully create ho gaya. Ab dashboard par apna project khol kar evidence, brief aur PDF workflow continue karein.',
          'assistant',
        );
      }
    } catch (e) {
      addMessage('Error: $e', 'assistant');
    } finally {
      if (mounted) {
        setState(() => busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scrollController.hasClients) {
            scrollController.animateTo(
              scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Studio Chat'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: messages.length + (busy ? 1 : 0),
              itemBuilder: (context, index) {
                if (busy && index == messages.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CircularProgressIndicator(),
                    ),
                  );
                }

                final item = messages[index];
                final isUser = item['sender'] == 'user';

                return Align(
                  alignment: isUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 340),
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: isUser
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SelectableText(item['text'] ?? ''),
                  ),
                );
              },
            ),
          ),

          if (choices.isNotEmpty && !busy && !finished)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: choices.map((choice) {
                  return ActionChip(
                    label: Text(choice),
                    onPressed: () => sendMessage(choice),
                  );
                }).toList(),
              ),
            ),

          if (readyForReview && !busy && !finished)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => sendMessage('approve'),
                      icon: const Icon(Icons.check),
                      label: const Text('Approve'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => sendMessage('cancel'),
                      child: const Text('Cancel'),
                    ),
                  ),
                ],
              ),
            ),

          if (!readyForReview && !finished)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.edit_note),
                  title: const Text('Extra instructions (optional)'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: TextField(
                        controller: promptController,
                        enabled: !busy,
                        minLines: 3,
                        maxLines: 7,
                        maxLength: 10000,
                        decoration: const InputDecoration(
                          hintText: 'Product ke liye apni extra instructions likhein...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (!readyForReview && !finished)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        enabled: !busy,
                        onSubmitted: (value) => sendMessage(value),
                        decoration: const InputDecoration(
                          hintText: 'Apna jawab likhein...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: busy
                          ? null
                          : () => sendMessage(controller.text),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),

          if (finished)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Back to Dashboard'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


class ProjectPage extends StatefulWidget {
  final int id;
  const ProjectPage({super.key, required this.id});
  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  Map<String, dynamic>? project;
  final controller = TextEditingController();
  final promptController = TextEditingController();
  final scrollController = ScrollController();
  final List<Map<String, String>> messages = [];
  final List<String> choices = [];
  final Set<String> selectedPlatforms = {};
  Map<String, dynamic> data = {};
  String step = 'loading';
  bool loading = true, busy = false, readyForReview = false;

  static const platforms = [
    'Etsy', 'Gumroad', 'Shopify', 'Amazon KDP', 'Payhip'
  ];

  String get base => '${AppConfig.apiBaseUrl}/projects/${widget.id}';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    controller.dispose();
    promptController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void say(String text, String sender) {
    messages.add({'text': text, 'sender': sender});
  }

  Future<void> load() async {
    try {
      final r = await http.get(Uri.parse(base), headers: await studioAuthHeaders()).timeout(
        const Duration(seconds: 20),
      );
      if (r.statusCode != 200) throw Exception(r.body);
      project = jsonDecode(r.body) as Map<String, dynamic>;
      promptController.text = (project!['custom_instructions'] ?? '').toString();
      if (mounted) setState(() => loading = false);
      beginChat();
    } catch (e) {
      if (mounted) setState(() {
        loading = false;
        say('Project load nahi ho saka: $e', 'assistant');
      });
    }
  }

  void ask(String text, String next, [List<String> options = const []]) {
    say(text, 'assistant');
    step = next;
    choices
      ..clear()
      ..addAll(options);
    readyForReview = false;
    if (mounted) setState(() {});
    scrollToEnd();
  }

  void scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void beginChat() {
    if (project == null) return;
    final evidence = project!['evidence'] as List? ?? [];
    final brief = (project!['brief'] ?? '').toString();
    final status = (project!['status'] ?? '').toString();

    if (status == 'draft_ready' || status == 'exported') {
      say('Aapka product draft pehle se saved hai.', 'assistant');
      say((project!['draft'] ?? '').toString(), 'assistant');
      ask('PDF export karne ke liye neeche button use karein.', 'complete');
    } else if (evidence.isEmpty) {
      ask(
        'Chaliye isi project ki research complete karte hain. '
        'Sab se pehle jis market listing ya source ko aapne khud check kiya, uska URL bhejein. '
        'Agar source abhi nahi hai to "Skip" likhein.',
        'evidence_url',
        ['Skip'],
      );
    } else if (brief.isEmpty) {
      startBrief();
    } else if (status == 'awaiting_approval') {
      say('Aapka saved product brief ye hai:\n$brief', 'assistant');
      ask('Kya aap is brief ko approve karte hain?', 'brief_review');
    } else if (status == 'approved') {
      startPlatforms();
    } else {
      startBrief();
    }
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    if (path == 'brief' || path == 'generate-draft') {
      body['custom_instructions'] = promptController.text.trim();
    }
    final r = await http.post(
      Uri.parse('$base/$path'),
      headers: await studioAuthHeaders(json: true),
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 30));
    final result = jsonDecode(r.body) as Map<String, dynamic>;
    if (r.statusCode >= 300) {
      throw Exception(result['detail'] ?? r.body);
    }
    return result;
  }

  void startBrief() {
    data.clear();
    ask(
      'Research evidence saved hai. Ab buyer ki problem batayein: '
      'ye product kis mushkil ko solve karega?',
      'brief_problem',
    );
  }

  Future<void> startPlatforms() async {
    selectedPlatforms.clear();
    try {
      final r = await http.get(Uri.parse('$base/platforms'), headers: await studioAuthHeaders());
      if (r.statusCode == 200) {
        final items = (jsonDecode(r.body)['platforms'] as List);
        for (final item in items) {
          if (item['selected'] == true) {
            selectedPlatforms.add(item['platform'].toString());
          }
        }
      }
    } catch (_) {}
    ask(
      'Product brief approved hai. Ab batayein aap kin marketplaces ke liye listing tayyar karna chahte hain. '
      'Neeche ek ya zyada platforms select karein, phir Done dabayein.',
      'platforms',
      [...platforms, 'Done'],
    );
  }

  Future<void> submit(String raw) async {
    final value = raw.trim();
    if (busy || value.isEmpty) return;

    setState(() {
      busy = true;
      choices.clear();
      say(value, 'user');
      controller.clear();
    });

    try {
      if (step == 'evidence_url') {
        if (value.toLowerCase() == 'skip') {
          say('Theek hai. Baghair source ke demand ya competition verify nahi hoga. '
              'Aap baad mein source add kar sakte hain.', 'assistant');
          startBrief();
        } else {
          data['source_url'] = value;
          ask('Is source/listing ka title kya hai?', 'evidence_title');
        }
      } else if (step == 'evidence_title') {
        data['source_title'] = value;
        ask('Aapne is listing ya source mein kya dekha? Sirf apne observed facts likhein.', 'evidence_notes');
      } else if (step == 'evidence_notes') {
        data['notes'] = value;
        ask('Demand ka kya signal observe kiya? Agar maloom nahi to "Not checked" likhein.', 'evidence_demand');
      } else if (step == 'evidence_demand') {
        data['demand_signal'] = value;
        ask('Competition ke bare mein kya observe kiya? Numbers sirf tab likhein jab khud verify kiye hon.', 'evidence_competition');
      } else if (step == 'evidence_competition') {
        data['competition_signal'] = value;
        await post('evidence', data);
        await reloadProject();
        say('Research evidence existing project mein save ho gaya.', 'assistant');
        startBrief();
      } else if (step == 'brief_problem') {
        data['problem'] = value;
        ask('Is product ko asal mein kaun khareedega? Target buyer batayein.', 'brief_buyer');
      } else if (step == 'brief_buyer') {
        data['buyer'] = value.trim();
        ask('Aapka product doosre similar products se kis tarah different hoga?', 'brief_difference');
      } else if (step == 'brief_difference') {
        data['differentiation'] = value;
        ask('Aapki suggested selling price kya hogi? Misal: \$4.99. Ya "Not set" likhein.', 'brief_price');
      } else if (step == 'brief_price') {
        final price = value.trim();
        if (price.length > 100) {
          ask('Price 100 characters se kam likhein. Misal: USA \$7.99; UK £6.49.', 'brief_price');
          return;
        }
        data['price_hypothesis'] = price.toLowerCase() == 'not set' ? '' : price;
        final result = await post('brief', data);
        await reloadProject();
        ask(
          'Product brief save ho gaya:\n\n${result['brief']}\n\n'
          'Review karein. Approve karne par product creation approval unlock hogi.',
          'brief_review',
        );
        readyForReview = true;
      } else if (step == 'brief_review') {
        if (['approve', 'yes', 'haan', 'han'].contains(value.toLowerCase())) {
          await post('approval', {'approved': true});
          await reloadProject();
          say('Product brief approved. Ab marketplace selection karte hain.', 'assistant');
          await startPlatforms();
        } else if (['decline', 'no', 'cancel', 'nahi'].contains(value.toLowerCase())) {
          await post('approval', {'approved': false});
          await reloadProject();
          ask('Approval decline ho gaya. Brief dobara banane ke liye buyer problem batayein.', 'brief_problem');
        } else {
          ask('Approve ya Decline select karein.', 'brief_review', ['Approve', 'Decline']);
          readyForReview = true;
        }
      } else if (step == 'platforms') {
        if (value.toLowerCase() == 'done') {
          if (selectedPlatforms.isEmpty) {
            ask('Kam az kam ek marketplace select karein.', 'platforms', [...platforms, 'Done']);
          } else {
            final result = await post('platform-selection', {
              'platforms': platforms.where(selectedPlatforms.contains).toList(),
            });
            ask(
              'Selected platforms: ${(result['selected'] as List).join(', ')}\n\n'
              'Kya aap in platforms ke liye listing/upload request approve karte hain?',
              'platform_review',
            );
            readyForReview = true;
          }
        } else {
          if (platforms.contains(value)) {
            if (selectedPlatforms.contains(value)) {
              selectedPlatforms.remove(value);
            } else {
              selectedPlatforms.add(value);
            }
            say(
              '$value ${selectedPlatforms.contains(value) ? 'select' : 'unselect'} ho gaya.',
              'assistant',
            );
            ask('Mazeed platforms select karein ya Done dabayein.', 'platforms', [...platforms, 'Done']);
          } else {
            ask(
              'Aapki instructions receive ho gayi hain. Marketplace select karne ke liye buttons use karein. '
              'Etsy, Gumroad aur Payhip select karke Done dabayein.',
              'platforms',
              [...platforms, 'Done'],
            );
          }
        }
      } else if (step == 'platform_review') {
        if (['approve', 'yes', 'haan', 'han'].contains(value.toLowerCase())) {
          final result = await post('platform-upload-approval', {'approved': true});
          say(result['message'].toString(), 'assistant');

          say('AI product draft generate ho raha hai. Thora intezar karein...', 'assistant');
          final generated = await post('generate-draft', {});
          await reloadProject();

          say(
            'AI product draft successfully generate aur save ho gaya.',
            'assistant',
          );
          say(
            (project?['draft'] ?? generated['draft'] ?? '').toString(),
            'assistant',
          );
          ask(
            'Aapka AI draft tayyar hai. PDF export karne ke liye dashboard ka button use karein.',
            'complete',
          );
        } else if (['cancel', 'no', 'nahi'].contains(value.toLowerCase())) {
          final result = await post('platform-upload-approval', {'approved': false});
          say(result['message']?.toString() ?? 'Marketplace approval cancel kar di gayi.', 'assistant');
          await reloadProject();
          ask('Marketplace request cancel ho gayi. Aap dashboard par wapas ja sakte hain.', 'complete');
        } else {
          ask('Approve ya Cancel select karein.', 'platform_review', ['Approve', 'Cancel']);
          readyForReview = true;
        }
      }
    } catch (e) {
      say('Error: $e', 'assistant');
      if (step == 'brief_review') {
        readyForReview = true;
        choices.addAll(['Approve', 'Decline']);
      } else if (step == 'platform_review') {
        readyForReview = true;
        choices.addAll(['Approve', 'Cancel']);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        scrollToEnd();
      }
    }
  }

  Future<void> reloadProject() async {
    final r = await http.get(Uri.parse(base), headers: await studioAuthHeaders());
    if (r.statusCode != 200) throw Exception(r.body);
    project = jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<void> exportPdf() async {
    final headers = await studioAuthHeaders();

    final response = await http.get(
      Uri.parse('$base/export/pdf?size=letter'),
      headers: headers,
    ).timeout(const Duration(seconds: 60));

    if (response.statusCode >= 300) {
      throw Exception(response.body);
    }

    final result = jsonDecode(response.body) as Map<String, dynamic>;
    final downloadPath = result['download_url'].toString();
    final downloadUrl = Uri.parse('${AppConfig.apiBaseUrl}$downloadPath');

    final download = await http.get(
      downloadUrl,
      headers: headers,
    ).timeout(const Duration(seconds: 90));

    if (download.statusCode != 200) {
      throw Exception('PDF download failed: ${download.statusCode}');
    }

    final directory = await getApplicationDocumentsDirectory();
    final projectId = result['project_id'];
    final file = File(
      '${directory.path}/Digital_Empire_Project_${projectId}_letter.pdf',
    );

    await file.writeAsBytes(download.bodyBytes, flush: true);

    final opened = await OpenFilex.open(file.path);
    if (opened.type != ResultType.done) {
      throw Exception('PDF save ho gayi, lekin open nahi hui: ${opened.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (project == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Project unavailable')));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(project!['name'] ?? 'Project Chat'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(label: Text('Project status: ${project!['status']}')),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.all(14),
              itemCount: messages.length + (busy ? 1 : 0),
              itemBuilder: (context, index) {
                if (busy && index == messages.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                final item = messages[index];
                final isUser = item['sender'] == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 350),
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: isUser
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SelectableText(item['text'] ?? ''),
                  ),
                );
              },
            ),
          ),
          if (step == 'platforms' && !busy)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 7,
                runSpacing: 6,
                children: choices.map((choice) {
                  final selected = selectedPlatforms.contains(choice);
                  return ActionChip(
                    avatar: choice == 'Done'
                        ? const Icon(Icons.check)
                        : Icon(selected ? Icons.check_box : Icons.add_box_outlined),
                    label: Text(choice),
                    onPressed: () {
                      if (choice == 'Done') {
                        submit('Done');
                      } else {
                        setState(() {
                          if (selected) {
                            selectedPlatforms.remove(choice);
                          } else {
                            selectedPlatforms.add(choice);
                          }
                        });
                      }
                    },
                  );
                }).toList(),
              ),
            )
          else if (choices.isNotEmpty && !busy)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                children: choices.map((choice) => ActionChip(
                  label: Text(choice),
                  onPressed: () => submit(choice),
                )).toList(),
              ),
            ),
          if (readyForReview && !busy)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => submit('Approve'),
                      child: const Text('Approve'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => submit(step == 'brief_review' ? 'Decline' : 'Cancel'),
                      child: Text(step == 'brief_review' ? 'Decline' : 'Cancel'),
                    ),
                  ),
                ],
              ),
            ),
          if (step == 'complete' && (project!['status'] == 'draft_ready' || project!['status'] == 'exported'))
            Padding(
              padding: const EdgeInsets.all(10),
              child: FilledButton.icon(
                onPressed: busy ? null : () async {
                  setState(() => busy = true);
                  try {
                    await exportPdf();
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                  } finally {
                    if (mounted) setState(() => busy = false);
                  }
                },
                icon: const Icon(Icons.download),
                label: const Text('Export & Download PDF'),
              ),
            ),
          if (step != 'complete')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.edit_note),
                  title: const Text('Extra instructions (optional)'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: TextField(
                        controller: promptController,
                        enabled: !busy,
                        minLines: 3,
                        maxLines: 7,
                        maxLength: 10000,
                        decoration: const InputDecoration(
                          hintText: 'Product ke liye apni extra instructions likhein...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (step != 'complete')
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        enabled: !busy,
                        onSubmitted: submit,
                        decoration: const InputDecoration(
                          hintText: 'Apna jawab likhein...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: busy ? null : () => submit(controller.text),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          if (step == 'complete')
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Back to Dashboard'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


class AIChatPage extends StatefulWidget {
  const AIChatPage({super.key});
  @override
  State<AIChatPage> createState() => _AIChatPageState();
}

class _AIChatPageState extends State<AIChatPage> {
  static const _historyKey = 'digital_empire_ai_chat_v1';
  static const _draftKey = 'digital_empire_ai_chat_draft_v1';

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = SpeechToText();
  final _tts = FlutterTts();
  final List<Map<String, String>> _messages = [];

  bool _busy = false;
  bool _speechReady = false;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _restore();
    _initVoice();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_historyKey);
    final draft = prefs.getString(_draftKey);
    if (!mounted) return;
    if (saved != null) {
      try {
        final decoded = jsonDecode(saved) as List;
        _messages.addAll(decoded.map((e) => Map<String, String>.from(e)));
      } catch (_) {}
    }
    if (draft != null) _input.text = draft;
    setState(() {});
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_historyKey, jsonEncode(_messages));
    await prefs.setString(_draftKey, _input.text);
  }

  Future<void> _initVoice() async {
    try {
      _speechReady = await _speech.initialize();
      await _tts.setSpeechRate(0.48);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _toggleMic() async {
    if (!_speechReady || _busy) return;
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final available = await _speech.initialize();
    if (!available) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Speech recognition is unavailable on this device.')),
        );
      }
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (result) {
        if (!mounted) return;
        setState(() => _input.text = result.recognizedWords);
        _save();
      },
    );
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;

    final previous = _messages.map((m) => {
      'role': m['role']!,
      'content': m['content']!,
    }).toList();

    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _input.clear();
      _busy = true;
    });
    await _save();

    try {
      final response = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/assistant-chat'),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({'message': text, 'history': previous}),
      ).timeout(const Duration(seconds: 180));

      if (response.statusCode >= 300) {
        throw Exception(response.body);
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final answer = (data['reply'] ?? '').toString();
      if (answer.isEmpty) throw Exception('AI returned an empty response.');

      if (!mounted) return;
      setState(() => _messages.add({'role': 'assistant', 'content': answer}));
      await _save();
    } catch (e) {
      if (mounted) {
        setState(() => _messages.add({
          'role': 'assistant',
          'content': 'Request failed: $e',
        }));
        await _save();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
  }

  Future<void> _clearHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear chat history?'),
        content: const Text('Saved AI chat messages on this device will be cleared.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _messages.clear());
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Empire AI Chat'),
        actions: [
          IconButton(
            tooltip: 'Clear chat history',
            onPressed: _busy ? null : _clearHistory,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Ask anything about digital products, market research, '
                        'ebooks, printables or your projects.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length + (_busy ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_busy && index == _messages.length) {
                        return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: CircularProgressIndicator(),
                          ),
                        );
                      }
                      final item = _messages[index];
                      final isUser = item['role'] == 'user';
                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 340),
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: isUser
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SelectableText(item['content'] ?? ''),
                              if (!isUser)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: IconButton(
                                    tooltip: 'Read reply aloud',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _tts.speak(item['content'] ?? ''),
                                    icon: const Icon(Icons.volume_up_outlined, size: 20),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: _listening ? 'Stop microphone' : 'Voice input',
                    onPressed: _busy ? null : _toggleMic,
                    icon: Icon(_listening ? Icons.mic : Icons.mic_none),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_busy,
                      minLines: 1,
                      maxLines: 6,
                      keyboardType: TextInputType.multiline,
                      onChanged: (_) => _save(),
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message or paste a long prompt...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
