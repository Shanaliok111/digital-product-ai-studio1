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
    builder: (context, child) => SelectionArea(
      child: child ?? const SizedBox.shrink(),
    ),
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
          } else if (value == 'guided') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatPage())).then((_) => refresh());
          } else if (value == 'ebooks') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const EbookCreatorPage()));
          } else if (value == 'my_products') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MyProductsPage()));
          } else if (value == 'profile') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilePage()));
          } else if (value == 'upgrade') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const UpgradePlanPage()));
          } else if (value == 'settings') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const StudioSettingsPage()));
          } else if (value == 'printables' || value == 'creator') {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const UniversalCreatorPage()));
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'ai_chat', child: ListTile(
            leading: Icon(Icons.auto_awesome), title: Text('AI Chat'))),
          PopupMenuItem(value: 'guided', child: ListTile(
            leading: Icon(Icons.playlist_add_check), title: Text('Guided Project Setup'))),
          PopupMenuItem(value: 'ebooks', child: ListTile(
            leading: Icon(Icons.menu_book), title: Text('AI eBook Creator'))),
          PopupMenuItem(value: 'my_products', child: ListTile(
            leading: Icon(Icons.inventory_2_outlined), title: Text('My Products'))),
          PopupMenuDivider(),
          PopupMenuItem(value: 'profile', child: ListTile(
            leading: Icon(Icons.account_circle_outlined), title: Text('Profile / Account'))),
          PopupMenuItem(value: 'upgrade', child: ListTile(
            leading: Icon(Icons.workspace_premium_outlined), title: Text('Upgrade Plan'))),
          PopupMenuItem(value: 'settings', child: ListTile(
            leading: Icon(Icons.settings_outlined), title: Text('Settings'))),
          PopupMenuDivider(),
          PopupMenuItem(value: 'creator', child: ListTile(
            leading: Icon(Icons.auto_awesome), title: Text('Product Creator'))),
          PopupMenuItem(value: 'printables', child: ListTile(
            leading: Icon(Icons.picture_as_pdf_outlined), title: Text('Printables'))),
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
      const Divider(height: 1),
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.auto_awesome)),
        title: const Text('AI Universal Product Creator'),
        subtitle: const Text('Create, review and export 12 product types'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const UniversalCreatorPage()),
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






class MyProductsPage extends StatefulWidget {
  const MyProductsPage({super.key});

  @override
  State<MyProductsPage> createState() => _MyProductsPageState();
}

class _MyProductsPageState extends State<MyProductsPage> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final response = await http.get(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/products'),
        headers: await studioAuthHeaders(),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('Products could not be loaded (${response.statusCode}).');
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['items'] is! List) {
        throw Exception('Invalid products response.');
      }
      final loaded = (data['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (mounted) setState(() => items = loaded);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> downloadProduct(
    Map<String, dynamic> item, {
    String? size,
  }) async {
    try {
      final urls = item['download_urls'];
      String? path;
      if (item['type'] == 'ebook') {
        path = item['download_url']?.toString();
      } else if (urls is Map && size != null) {
        path = urls[size]?.toString();
      }

      final id = item['id']?.toString() ?? '';
      if (!RegExp(r'^[a-f0-9]{12}$').hasMatch(id) ||
          path == null ||
          !path.startsWith('/studio/')) {
        throw Exception('Invalid download information.');
      }

      final response = await http.get(
        Uri.parse('${AppConfig.apiBaseUrl}$path'),
        headers: await studioAuthHeaders(),
      ).timeout(const Duration(seconds: 120));

      if (response.statusCode != 200 ||
          response.bodyBytes.length < 4 ||
          String.fromCharCodes(response.bodyBytes.take(4)) != '%PDF') {
        throw Exception('PDF download failed or file is invalid.');
      }

      final directory = await getApplicationDocumentsDirectory();
      final safeTitle = (item['title']?.toString() ?? 'Product')
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
      final file = File('${directory.path}/${safeTitle}_$id.pdf');
      await file.writeAsBytes(response.bodyBytes, flush: true);

      final opened = await OpenFilex.open(file.path);
      if (opened.type != ResultType.done) {
        throw Exception('PDF saved, but could not open: ${opened.message}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Download failed: $e')),
        );
      }
    }
  }


  Future<void> reviewEbook(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (!RegExp(r'^[a-f0-9]{12}$').hasMatch(id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid eBook ID.')),
      );
      return;
    }

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EbookReviewPage(
          ebookId: id,
          ebookTitle: item['title']?.toString() ?? 'eBook',
        ),
      ),
    );

    if (changed == true && mounted) {
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Products'),
        actions: [
          IconButton(
            tooltip: 'Refresh products',
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Your saved eBooks and product drafts',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (error != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: const Text('Could not load products'),
                  subtitle: Text(error!),
                  trailing: IconButton(
                    onPressed: refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
              ),
            if (!loading && error == null && items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 35),
                child: Center(
                  child: Text('No saved products yet. Create an eBook or product draft first.'),
                ),
              ),
            if (!loading && error == null)
              ...items.map((item) {
                final type = item['type']?.toString() ?? 'product';
                final status = item['status']?.toString() ?? 'pending';
                final sizes = item['available_sizes'];
                final hasSizes = sizes is List && sizes.isNotEmpty;
                final isEbook = type == 'ebook';
                final canDownload = isEbook
                    ? item['download_url'] != null
                    : hasSizes;

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            child: Icon(isEbook ? Icons.menu_book : Icons.description),
                          ),
                          title: Text(item['title']?.toString() ?? 'Untitled'),
                          subtitle: Text(
                            '${isEbook ? 'eBook' : type.replaceAll('_', ' ')} • $status',
                          ),
                        ),
                        if (item['chapters'] != null)
                          Text('Chapters: ${item['chapters']}'),
                        if (item['pages'] != null)
                          Text('Pages: ${item['pages']}'),
                        const SizedBox(height: 8),
                        if (isEbook && status == 'pending')
                          FilledButton.icon(
                            onPressed: () => reviewEbook(item),
                            icon: const Icon(Icons.rate_review),
                            label: const Text('Review eBook'),
                          ),
                        if (canDownload && isEbook)
                          FilledButton.icon(
                            onPressed: () => downloadProduct(item),
                            icon: const Icon(Icons.download),
                            label: const Text('Download eBook PDF'),
                          ),
                        if (canDownload && !isEbook)
                          Wrap(
                            spacing: 8,
                            children: [
                              if (sizes.contains('letter'))
                                OutlinedButton.icon(
                                  onPressed: () => downloadProduct(item, size: 'letter'),
                                  icon: const Icon(Icons.download),
                                  label: const Text('US Letter PDF'),
                                ),
                              if (sizes.contains('a4'))
                                OutlinedButton.icon(
                                  onPressed: () => downloadProduct(item, size: 'a4'),
                                  icon: const Icon(Icons.download),
                                  label: const Text('A4 PDF'),
                                ),
                            ],
                          ),
                        if (!canDownload)
                          const Text(
                            'PDF abhi available nahi. Product approval aur export status check karein.',
                          ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}


class EbookReviewPage extends StatefulWidget {
  final String ebookId;
  final String ebookTitle;

  const EbookReviewPage({
    super.key,
    required this.ebookId,
    required this.ebookTitle,
  });

  @override
  State<EbookReviewPage> createState() => _EbookReviewPageState();
}

class _EbookReviewPageState extends State<EbookReviewPage> {
  Map<String, dynamic>? book;
  bool loading = true;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadBook();
  }

  Future<void> loadBook() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final response = await http.get(
        Uri.parse(
          '${AppConfig.apiBaseUrl}/studio/ebooks/${widget.ebookId}',
        ),
        headers: await studioAuthHeaders(),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200) {
        throw Exception('eBook could not be loaded (${response.statusCode}).');
      }

      final data = jsonDecode(response.body);
      if (data is! Map || data['book'] is! Map) {
        throw Exception('Invalid eBook review response.');
      }

      if (mounted) {
        setState(() {
          book = Map<String, dynamic>.from(data['book'] as Map);
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> submitApproval(bool approved) async {
    if (busy) return;

    if (!approved) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reject this eBook?'),
          content: const Text(
            'The eBook will be marked rejected and its PDF will not be available.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reject eBook'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() => busy = true);

    try {
      final response = await http.post(
        Uri.parse(
          '${AppConfig.apiBaseUrl}/studio/ebooks/${widget.ebookId}/approval',
        ),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({'approved': approved}),
      ).timeout(const Duration(seconds: 120));

      if (response.statusCode != 200) {
        throw Exception('Approval failed (${response.statusCode}): ${response.body}');
      }

      final data = jsonDecode(response.body);
      if (data is! Map) {
        throw Exception('Invalid approval response.');
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                (approved ? 'eBook approved.' : 'eBook rejected.'),
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update approval: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget section(String heading, dynamic content) {
    final value = content?.toString().trim() ?? '';
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(value),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chaptersRaw = book?['chapters'];
    final chapterList = chaptersRaw is List ? chaptersRaw : const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Review eBook')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('Could not load eBook: $error'),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: loadBook,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  ],
                )
              : book == null
                  ? const Center(child: Text('No eBook content found.'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          book!['title']?.toString() ?? widget.ebookTitle,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if ((book!['subtitle']?.toString() ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 12),
                            child: Text(book!['subtitle'].toString()),
                          ),
                        Chip(
                          label: Text(
                            'Status: ${book!['approval_status'] ?? 'pending'}',
                          ),
                        ),
                        section('Introduction', book!['introduction']),
                        for (var i = 0; i < chapterList.length; i++)
                          if (chapterList[i] is Map) ...[
                            section(
                              'Chapter ${i + 1}: ${chapterList[i]['heading'] ?? ''}',
                              chapterList[i]['content'],
                            ),
                          ],
                        section('Conclusion', book!['conclusion']),
                        if (book!['key_takeaways'] is List) ...[
                          const Text(
                            'Key Takeaways',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          ...((book!['key_takeaways'] as List).map(
                            (item) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.check_circle_outline),
                              title: Text(item.toString()),
                            ),
                          )),
                        ],
                        const SizedBox(height: 12),
                        const Text(
                          'Please review the complete content before approving.',
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: busy ? null : () => submitApproval(true),
                          icon: const Icon(Icons.check_circle),
                          label: Text(
                            busy ? 'Please wait...' : 'Approve & Generate PDF',
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: busy ? null : () => submitApproval(false),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Reject eBook'),
                        ),
                      ],
                    ),
    );
  }
}


class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile / Account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CircleAvatar(
            radius: 38,
            child: Icon(Icons.person_outline, size: 40),
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email'),
                  subtitle: Text(user?.email ?? 'Not available'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.fingerprint),
                  title: const Text('Account ID'),
                  subtitle: SelectableText(user?.id ?? 'Not available'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Account created'),
                  subtitle: Text(user?.createdAt ?? 'Not available'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Private owner account. Access is controlled by the existing '
            'account verification system.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class UpgradePlanPage extends StatelessWidget {
  const UpgradePlanPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upgrade Plan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Icon(Icons.workspace_premium_outlined, size: 58),
          const SizedBox(height: 16),
          Text(
            'Digital Product AI Studio Plans',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 18),
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('Current access'),
              subtitle: Text(
                'Your existing owner account access remains active.',
              ),
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Pro plan'),
              subtitle: Text(
                'Paid upgrades are not available yet. No payment will be '
                'taken from this screen.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Plan pricing, billing and subscription management will be '
            'shown here when officially integrated.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class StudioSettingsPage extends StatelessWidget {
  const StudioSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Card(
            child: ListTile(
              leading: Icon(Icons.translate),
              title: Text('AI language'),
              subtitle: Text(
                'AI Chat detects the language of your message. '
                'Product language can be entered in the creator form.',
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.history),
              title: Text('Chat history'),
              subtitle: Text(
                'Conversations are saved locally on this device. '
                'They are not automatically synced to the cloud.',
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Account security'),
              subtitle: Text(
                'Private owner verification remains enabled. '
                'Sign out is available from the dashboard.',
              ),
            ),
          ),
        ],
      ),
    );
  }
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
                  Text('AI is writing your eBook for review.'),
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
                      'eBook ready for review',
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
                              final id = result?['ebook_id']?.toString() ?? '';
                              if (!RegExp(r'^[a-f0-9]{12}$').hasMatch(id)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Invalid eBook ID.')),
                                );
                                return;
                              }
                              await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => EbookReviewPage(
                                    ebookId: id,
                                    ebookTitle: result?['title']?.toString() ?? 'eBook',
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.rate_review),
                      label: const Text('Review eBook'),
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

  String uiText(String en, String roman, String ur, String sd, String ar) {
    switch (Localizations.localeOf(context).languageCode) {
      case 'ur': return ur;
      case 'sd': return sd;
      case 'ar': return ar;
      default: return en;
    }
  }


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
            'ui_language': Localizations.localeOf(context).languageCode,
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
        addMessage(
          uiText(
            'Project was not created. You can start again anytime.',
            'Project create nahi hua. Aap jab chahein dobara shuru kar sakte hain.',
            'پروجیکٹ نہیں بنایا گیا۔ آپ دوبارہ شروع کر سکتے ہیں۔',
            'پروجيڪٽ نه ٺهيو. توهان ٻيهر شروع ڪري سگهو ٿا.',
            'لم يتم إنشاء المشروع. يمكنك البدء مجدداً في أي وقت.',
          ),
          'assistant',
        );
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
          uiText(
            'Project created successfully. Open it from the dashboard to continue.',
            'Project successfully create ho gaya. Dashboard se project khol kar aage chalein.',
            'پروجیکٹ کامیابی سے بن گیا۔ آگے بڑھنے کے لیے اسے ڈیش بورڈ سے کھولیں۔',
            'پروجيڪٽ ڪاميابي سان ٺهي ويو. اڳتي وڌڻ لاءِ ڊيش بورڊ مان کوليو.',
            'تم إنشاء المشروع بنجاح. افتحه من لوحة التحكم للمتابعة.',
          ),
          'assistant',
        );
      }
    } catch (e) {
      addMessage(
        uiText(
          'Something went wrong. Please try again.',
          'Kuch masla hua hai. Dobara koshish karein.',
          'کچھ مسئلہ ہوا ہے۔ دوبارہ کوشش کریں۔',
          'ڪجهه مسئلو ٿيو آهي. ٻيهر ڪوشش ڪريو.',
          'حدث خطأ. يرجى المحاولة مرة أخرى.',
        ),
        'assistant',
      );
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
                      label: Text(uiText('Approve', 'Manzoor karein', 'منظور کریں', 'منظور ڪريو', 'موافقة')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => sendMessage('cancel'),
                      child: Text(uiText('Cancel', 'Mansookh karein', 'منسوخ کریں', 'رد ڪريو', 'إلغاء')),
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
                  title: Text(uiText('Extra instructions (optional)', 'Mazeed hidayaat (ikhtiyari)', 'اضافی ہدایات (اختیاری)', 'وڌيڪ هدايتون (اختياري)', 'تعليمات إضافية (اختياري)')),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: TextField(
                        controller: promptController,
                        enabled: !busy,
                        minLines: 3,
                        maxLines: 7,
                        maxLength: 10000,
                        decoration: InputDecoration(
                          hintText: uiText('Write extra product instructions...', 'Product ke liye mazeed hidayaat likhein...', 'پروڈکٹ کے لیے اضافی ہدایات لکھیں...', 'پراڊڪٽ لاءِ وڌيڪ هدايتون لکو...', 'اكتب تعليمات إضافية للمنتج...'),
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
                        decoration: InputDecoration(
                          hintText: uiText('Type your answer...', 'Apna jawab likhein...', 'اپنا جواب لکھیں...', 'پنهنجو جواب لکو...', 'اكتب إجابتك...'),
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
  static const _conversationsKey = 'digital_empire_ai_chat_conversations_v2';
  static const _activeConversationKey = 'digital_empire_ai_chat_active_v2';

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = SpeechToText();
  final _tts = FlutterTts();
  final List<Map<String, String>> _messages = [];
  final List<Map<String, dynamic>> _conversations = [];
  String _activeConversationId = "";
  String _conversationTitle = "New Chat";

  bool _busy = false;

  bool _restoring = true;
  bool _speechReady = false;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _restore();
    _initVoice();
  }

  Future<void> _restore() async {
    try {
          final prefs = await SharedPreferences.getInstance();
          final savedChats = prefs.getString(_conversationsKey);
          final activeId = prefs.getString(_activeConversationKey);

          if (savedChats != null) {
            try {
              final decoded = jsonDecode(savedChats) as List;
              _conversations.addAll(
                decoded.map((e) => Map<String, dynamic>.from(e)),
              );
            } catch (_) {}
          }

          if (_conversations.isEmpty) {
            final oldSaved = prefs.getString(_historyKey);
            final oldDraft = prefs.getString(_draftKey);
            final oldMessages = <Map<String, String>>[];

            if (oldSaved != null) {
              try {
                final decoded = jsonDecode(oldSaved) as List;
                oldMessages.addAll(
                  decoded.map((e) => Map<String, String>.from(e)),
                );
              } catch (_) {}
            }

            if (oldMessages.isNotEmpty || (oldDraft ?? '').isNotEmpty) {
              final firstUser = oldMessages.firstWhere(
                (m) => m['role'] == 'user',
                orElse: () => <String, String>{},
              );
              final title = (firstUser['content'] ?? 'Previous Chat').trim();
              _activeConversationId =
                  DateTime.now().microsecondsSinceEpoch.toString();

              _conversations.add({
                'id': _activeConversationId,
                'title': title.length > 32 ? '${title.substring(0, 32)}...' : title,
                'updatedAt': DateTime.now().toIso8601String(),
                'messages': oldMessages,
                'draft': oldDraft ?? '',
              });
            }
          }

          if (_conversations.isNotEmpty) {
            final selected = _conversations.firstWhere(
              (c) => c['id'] == activeId,
              orElse: () => _conversations.first,
            );
            _activeConversationId = selected['id'].toString();
            _conversationTitle = selected['title']?.toString() ?? 'New Chat';
            final messages = selected['messages'];
            if (messages is List) {
              _messages.addAll(
                messages.map((e) => Map<String, String>.from(e)),
              );
            }
            _input.text = selected['draft']?.toString() ?? '';
          }

          if (!mounted) return;
          setState(() {});
          await _save();
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();

    if (_activeConversationId.isNotEmpty) {
      final index = _conversations.indexWhere(
        (c) => c['id'] == _activeConversationId,
      );
      final record = <String, dynamic>{
        'id': _activeConversationId,
        'title': _conversationTitle,
        'updatedAt': DateTime.now().toIso8601String(),
        'messages': _messages,
        'draft': _input.text,
      };

      if (index >= 0) {
        _conversations[index] = record;
      } else {
        _conversations.insert(0, record);
      }
    }

    await prefs.setString(_historyKey, jsonEncode(_messages));
    await prefs.setString(_draftKey, _input.text);
    await prefs.setString(_conversationsKey, jsonEncode(_conversations));
    if (_activeConversationId.isNotEmpty) {
      await prefs.setString(_activeConversationKey, _activeConversationId);
    }
  }

  Future<void> _newChat() async {
    if (_busy || _restoring) return;
    await _save();

    setState(() {
      _messages.clear();
      _input.clear();
      _activeConversationId =
          DateTime.now().microsecondsSinceEpoch.toString();
      _conversationTitle = 'New Chat';
    });
    await _save();
  }

  Future<void> _openConversation(String id) async {
    if (_busy || _restoring) return;
    await _save();

    final chat = _conversations.firstWhere(
      (c) => c['id'].toString() == id,
    );
    final savedMessages = chat['messages'];

    setState(() {
      _messages.clear();
      if (savedMessages is List) {
        _messages.addAll(
          savedMessages.map((e) => Map<String, String>.from(e)),
        );
      }
      _activeConversationId = id;
      _conversationTitle = chat['title']?.toString() ?? 'New Chat';
      _input.text = chat['draft']?.toString() ?? '';
    });
    await _save();
  }

  Future<void> _renameConversation(String id) async {
    if (_busy || _restoring) return;
    final chat = _conversations.firstWhere(
      (c) => c['id'].toString() == id,
    );
    final controller = TextEditingController(
      text: chat['title']?.toString() ?? 'New Chat',
    );

    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename conversation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(
            hintText: 'Conversation name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (title == null || title.isEmpty) return;
    chat['title'] = title;
    if (_activeConversationId == id) {
      _conversationTitle = title;
    }
    if (mounted) setState(() {});
    await _save();
  }

  Future<void> _deleteConversation(String id) async {
    if (_busy || _restoring) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: const Text(
          'This conversation will be deleted from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final wasActive = _activeConversationId == id;
    _conversations.removeWhere((c) => c['id'].toString() == id);

    if (wasActive) {
      if (_conversations.isNotEmpty) {
        final next = _conversations.first;
        final nextMessages = next['messages'];
        setState(() {
          _messages.clear();
          if (nextMessages is List) {
            _messages.addAll(
              nextMessages.map((e) => Map<String, String>.from(e)),
            );
          }
          _activeConversationId = next['id'].toString();
          _conversationTitle = next['title']?.toString() ?? 'New Chat';
          _input.text = next['draft']?.toString() ?? '';
        });
        await _save();
      } else {
        setState(() {
          _messages.clear();
          _input.clear();
          _activeConversationId = '';
          _conversationTitle = 'New Chat';
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_activeConversationKey);
        await prefs.remove(_historyKey);
        await prefs.remove(_draftKey);
        await prefs.setString(_conversationsKey, jsonEncode(_conversations));
      }
    } else {
      await _save();
    }
    if (mounted) setState(() {});
  }

  Future<void> _showChatHistory() async {
    if (_busy || _restoring) return;

    await _save();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chat History'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: _conversations.isEmpty
              ? const Center(child: Text('No saved conversations yet.'))
              : ListView.builder(
                  itemCount: _conversations.length,
                  itemBuilder: (context, index) {
                    final chat = _conversations[index];
                    final id = chat['id'].toString();
                    final title = chat['title']?.toString() ?? 'New Chat';
                    final messages = chat['messages'];
                    final count = messages is List ? messages.length : 0;

                    return ListTile(
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(title, maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      subtitle: Text('$count messages'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openConversation(id);
                      },
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          Navigator.pop(ctx);
                          if (action == 'rename') {
                            _renameConversation(id);
                          } else if (action == 'delete') {
                            _deleteConversation(id);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _initVoice() async {
    try {
      _speechReady = await _speech.initialize();
      await _tts.setSpeechRate(0.48);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _toggleMic() async {
    if (!_speechReady || _busy || _restoring) return;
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
    if (text.isEmpty || _busy || _restoring) return;

    final previous = _messages.map((m) => {
      'role': m['role']!,
      'content': m['content']!,
    }).toList();

    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _input.clear();
      _busy = true;
    });

    try {
      // Local history save best-effort hai; iski failure se request nahi rukegi.
      try {
        await _save();
      } catch (_) {}

      final response = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/studio/assistant-chat'),
        headers: await studioAuthHeaders(json: true),
        body: jsonEncode({'message': text, 'history': previous}),
      ).timeout(const Duration(seconds: 180));

      if (response.statusCode >= 300) {
        throw Exception('Request rejected');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final answer = (data['reply'] ?? '').toString().trim();
      if (answer.isEmpty) {
        throw Exception('Empty AI response');
      }

      if (!mounted) return;
      setState(() {
        _messages.add({'role': 'assistant', 'content': answer});
      });

      try {
        await _save();
      } catch (_) {}
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.add({
            'role': 'assistant',
            'content': "Message send nahi ho saka. Internet connection aur login check karke dobara koshish karein.",
          });
        });
        try {
          await _save();
        } catch (_) {}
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
    if (_busy || _restoring) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all chat history?'),
        content: const Text(
          'All saved AI conversations and drafts on this device will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
    await prefs.remove(_draftKey);
    await prefs.remove(_conversationsKey);
    await prefs.remove(_activeConversationKey);

    if (!mounted) return;
    setState(() {
      _messages.clear();
      _conversations.clear();
      _input.clear();
      _activeConversationId = '';
      _conversationTitle = 'New Chat';
    });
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
        title: Text(_conversationTitle),
        actions: [
          IconButton(
            tooltip: 'New Chat',
            onPressed: _busy || _restoring ? null : _newChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: 'Chat History',
            onPressed: _busy || _restoring ? null : _showChatHistory,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Clear All History',
            onPressed: _busy || _restoring ? null : _clearHistory,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _restoring
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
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
                    onPressed: _busy || _restoring ? null : _toggleMic,
                    icon: Icon(_listening ? Icons.mic : Icons.mic_none),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_busy && !_restoring,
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
                    onPressed: _busy || _restoring ? null : _send,
                    tooltip: 'Send message',
                    icon: const Icon(Icons.arrow_upward),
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


class UniversalCreatorPage extends StatefulWidget {
  const UniversalCreatorPage({super.key});

  @override
  State<UniversalCreatorPage> createState() => _UniversalCreatorPageState();
}

class _UniversalCreatorPageState extends State<UniversalCreatorPage> {
  final _title = TextEditingController();
  final _topic = TextEditingController();
  final _audience = TextEditingController(text: 'General audience');
  final _language = TextEditingController(text: 'English');

  static const Map<String, String> _types = {
    'ebook': 'eBook',
    'activity_book': 'Printable Activity Book',
    'coloring_book': 'Coloring Book',
    'puzzle_book': 'Puzzle and Game Book',
    'workbook': 'Workbook',
    'planner': 'Planner',
    'journal': 'Journal',
    'flashcards': 'Flashcards',
    'greeting_cards': 'Greeting Cards',
    'business_templates': 'Business Templates',
    'worksheets': 'Educational Worksheets',
    'digital_bundle': 'Digital Product Bundle',
  };

  String _type = 'activity_book';
  int _pageCount = 10;
  String _size = 'letter';
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _result;
  String? _approval;

  String get _draftId => (_result?['draft_id'] ?? '').toString();

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$path');
    final headers = await studioAuthHeaders(json: body != null);
    late http.Response response;

    if (method == 'POST') {
      response = await http.post(
        uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      ).timeout(const Duration(seconds: 300));
    } else {
      response = await http.get(
        uri,
        headers: headers,
      ).timeout(const Duration(seconds: 180));
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? (decoded['detail'] ?? decoded['message'] ?? response.body)
          : response.body;
      throw Exception(message.toString());
    }

    if (decoded is! Map) {
      throw Exception('Server response format is invalid.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _createDraft() async {
    if (_title.text.trim().length < 2 || _topic.text.trim().length < 5) {
      setState(() => _error = 'Title aur topic dono mukammal likhein.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _approval = null;
    });

    try {
      final data = await _requestJson(
        'POST',
        '/studio/product-create',
        body: {
          'title': _title.text.trim(),
          'product_type': _type,
          'topic': _topic.text.trim(),
          'audience': _audience.text.trim(),
          'language': _language.text.trim(),
          'page_count': _pageCount,
        },
      );
      if (!mounted) return;
      setState(() {
        _result = data;
        _approval = 'pending';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setApproval(bool approved) async {
    if (_draftId.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final data = await _requestJson(
        'POST',
        '/studio/product-create/$_draftId/approval',
        body: {'approved': approved},
      );
      if (!mounted) return;
      setState(() {
        _approval = approved ? 'approved' : 'rejected';
        _result = {...?_result, ...data};
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          approved ? 'Draft approved.' : 'Draft rejected.',
        )),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_draftId.isEmpty || _approval != 'approved') return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final export = await _requestJson(
        'POST',
        '/studio/product-create/$_draftId/export/pdf?size=$_size',
      );

      final downloadPath = (export['download_url'] ?? '').toString();
      final expected = '/studio/product-create/$_draftId/download/pdf';
      if (!downloadPath.startsWith(expected)) {
        throw Exception('Server ne unexpected download address diya.');
      }

      final response = await http.get(
        Uri.parse('${AppConfig.apiBaseUrl}$downloadPath'),
        headers: await studioAuthHeaders(),
      ).timeout(const Duration(seconds: 180));

      if (response.statusCode != 200) {
        throw Exception('PDF download failed: HTTP ${response.statusCode}');
      }
      if (response.bodyBytes.length < 5 ||
          String.fromCharCodes(response.bodyBytes.take(4)) != '%PDF') {
        throw Exception('Downloaded file valid PDF nahi hai.');
      }

      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/digital_product_${_draftId}_$_size.pdf',
      );
      await file.writeAsBytes(response.bodyBytes, flush: true);

      if (!mounted) return;
      await OpenFilex.open(file.path);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF saved: ${file.path}')),
      );
      setState(() {
        _result = {...?_result, 'pdf_ready': true};
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    int lines = 1,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          alignLabelWithHint: lines > 1,
        ),
      ),
    );
  }

  Widget _buildDraftPreview() {
    final draftValue = _result?['draft'];
    if (draftValue is! Map) return const SizedBox.shrink();

    final draft = Map<String, dynamic>.from(draftValue);
    final pages = draft['pages'] is List ? draft['pages'] as List : [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 28),
        Text(
          (draft['title'] ?? 'Product draft').toString(),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        if (draft['subtitle'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(draft['subtitle'].toString()),
          ),
        if (draft['description'] != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(draft['description'].toString()),
          ),
        Text('Draft pages: ${pages.length}'),
        const SizedBox(height: 8),
        ...pages.asMap().entries.map((entry) {
          final pageValue = entry.value;
          final page = pageValue is Map
              ? Map<String, dynamic>.from(pageValue)
              : <String, dynamic>{};
          final heading = (page['heading'] ?? 'Page ${entry.key + 1}')
              .toString();

          return Card(
            child: ExpansionTile(
              title: Text('${entry.key + 1}. $heading'),
              subtitle: Text(
                (page['page_type'] ?? '').toString(),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (page['instructions'] != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Instructions: ${page['instructions']}'),
                  ),
                if (page['content'] != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(page['content'].toString()),
                    ),
                  ),
                if (page['items'] != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Items: ${page['items']}'),
                    ),
                  ),
              ],
            ),
          );
        }),
        if (draft['quality_notes'] != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Quality notes: ${draft['quality_notes']}'),
          ),
        if (draft['fact_check_notes'] != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Fact check: ${draft['fact_check_notes']}'),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _topic.dispose();
    _audience.dispose();
    _language.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasDraft = _result != null;

    return Scaffold(
      appBar: AppBar(title: const Text('AI Universal Product Creator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Create a product draft, review every page, then approve it '
            'before PDF export.',
          ),
          const SizedBox(height: 16),
          _field('Product title', _title),
          DropdownButtonFormField<String>(
            value: _type,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Product type',
              border: OutlineInputBorder(),
            ),
            items: _types.entries.map((entry) {
              return DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value),
              );
            }).toList(),
            onChanged: _busy || hasDraft
                ? null
                : (value) {
                    if (value != null) setState(() => _type = value);
                  },
          ),
          const SizedBox(height: 12),
          _field('Topic and product instructions', _topic, lines: 5),
          _field('Target audience', _audience),
          _field('Language', _language),
          DropdownButtonFormField<int>(
            value: _pageCount,
            decoration: const InputDecoration(
              labelText: 'Number of pages',
              border: OutlineInputBorder(),
            ),
            items: List.generate(28, (i) => i + 3).map((n) {
              return DropdownMenuItem(value: n, child: Text('$n pages'));
            }).toList(),
            onChanged: _busy || hasDraft
                ? null
                : (value) {
                    if (value != null) setState(() => _pageCount = value);
                  },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || hasDraft ? null : _createDraft,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Generate product draft'),
          ),
          if (hasDraft)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _result = null;
                        _approval = null;
                        _error = null;
                      }),
              child: const Text('Start a new product'),
            ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!),
              ),
            ),
          if (hasDraft) ...[
            _buildDraftPreview(),
            const SizedBox(height: 12),
            const Text(
              'Important: Current PDF export is a formatted text document. '
              'It does not yet create finished illustrations, card artwork, '
              'or visual game boards.',
            ),
            const SizedBox(height: 12),
            Text('Approval status: ${_approval ?? 'pending'}'),
            if (_approval == 'pending') ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _setApproval(true),
                icon: const Icon(Icons.check),
                label: const Text('Approve this draft'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _setApproval(false),
                icon: const Icon(Icons.close),
                label: const Text('Reject this draft'),
              ),
            ],
            if (_approval == 'approved') ...[
              DropdownButtonFormField<String>(
                value: _size,
                decoration: const InputDecoration(
                  labelText: 'PDF page size',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'letter', child: Text('US Letter')),
                  DropdownMenuItem(value: 'a4', child: Text('A4')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _size = value);
                      },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _exportPdf,
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Export and download PDF'),
              ),
            ],
            if (_approval == 'rejected')
              const Text('This draft was rejected. Create a new draft to continue.'),
          ],
        ],
      ),
    );
  }
}
