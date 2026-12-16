// Ask to read a secret: where, which secret, which keys, and why. One
// page, top to bottom, like the console's request drawer. Only read
// requests: an update carries new values, and values never touch the
// phone, so those are made in the console.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/justification.dart';
import '../../core/session/auth.dart';
import '../../core/session/me.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import 'data.dart';

class NewRequestScreen extends ConsumerStatefulWidget {
  const NewRequestScreen({super.key});

  @override
  ConsumerState<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends ConsumerState<NewRequestScreen> {
  String? _projectId;
  String? _envName;
  String? _secretRef;
  final _picked = <String>{};
  bool _allKeys = true;
  final _typedKeys = TextEditingController();
  final _why = TextEditingController();
  bool _tried = false;
  bool _busy = false;
  ({String? field, String text})? _serverError;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider);
    if (auth is AuthSignedIn) {
      final projects = _projects(auth.me);
      if (projects.length == 1) _pickProject(projects.single);
    }
    _why.addListener(() => setState(() {}));
    _typedKeys.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typedKeys.dispose();
    _why.dispose();
    super.dispose();
  }

  List<MeProject> _projects(Me me) =>
      me.projects.where((p) => p.status == 'active' && p.environments.isNotEmpty).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  void _pickProject(MeProject p) {
    _projectId = p.id;
    _envName = p.environments.length == 1 ? p.environments.single.name : null;
    _clearSecret();
  }

  void _clearSecret() {
    _secretRef = null;
    _picked.clear();
    _allKeys = true;
    _typedKeys.clear();
    _serverError = null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.sb;

    final projects = _projects(auth.me);
    final project = projects.where((p) => p.id == _projectId).firstOrNull;
    final env = project?.environments.where((e) => e.name == _envName).firstOrNull;
    final secretsAsync = project != null && env != null ? ref.watch(envSecretsProvider((project.id, env.id))) : null;
    final secrets = secretsAsync?.value ?? const <SecretOption>[];
    final secret = secrets.where((s) => s.ref == _secretRef).firstOrNull;

    // Null asks for every key.
    final List<String>? keys = secret == null
        ? const []
        : secret.allKeys
        ? (_allKeys ? null : _typedKeys.text.split(RegExp(r'[\s,]+')).where((k) => k.isNotEmpty).toList())
        : secret.keys.where(_picked.contains).toList();

    final why = _why.text.trim();
    final errors = <String, String>{
      if (project == null || env == null)
        'scope': 'Choose a project and environment.'
      else if (secret == null)
        'secret': 'Choose a secret.',
      if (secret != null && keys != null && keys.isEmpty)
        'keys': secret.allKeys ? 'Name at least one key, or choose all keys.' : 'Pick at least one key.',
      if (why.length < whyMin)
        'why': 'Explain the task in at least $whyMin characters (${why.length} so far).'
      else if (looksLikeASecret(why))
        'why': 'This looks like a secret value. Describe the task instead.',
    };
    String? show(String k) => (_tried ? errors[k] : null) ?? (_serverError?.field == k ? _serverError!.text : null);

    Future<void> send() async {
      setState(() {
        _tried = true;
        _serverError = null;
      });
      if (errors.isNotEmpty) return;
      setState(() => _busy = true);
      try {
        final created = await submitReadRequest(
          ref.read(apiProvider),
          projectId: project!.id,
          environment: env!.name,
          secret: secret!,
          keys: keys,
          justification: why,
        );
        ref.invalidate(myRequestsProvider);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request sent.')));
        context.pushReplacement('/r/${created.id}');
      } catch (e) {
        if (mounted) setState(() => _serverError = submitError(e));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }

    Widget fieldError(String? text) => text == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 6, Sb.pad, 0),
            child: Text(
              text,
              style: t.bodySmall!.copyWith(color: c.bad, fontWeight: FontWeight.w500),
            ),
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Request access')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // Where.
          const SectionLabel('Project'),
          if (projects.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Sb.pad),
              child: Text('You aren\'t in any project with environments yet. Ask a project admin to add you.'),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
              child: DropdownButtonFormField<String>(
                initialValue: _projectId,
                isExpanded: true,
                hint: const Text('Choose a project'),
                items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
                onChanged: (id) => setState(() => _pickProject(projects.firstWhere((p) => p.id == id))),
              ),
            ),
          if (project != null) ...[
            const SectionLabel('Environment'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in project.environments)
                    ChoiceChip(
                      label: Text(e.name),
                      selected: e.name == _envName,
                      showCheckmark: false,
                      side: e.kind == 'prod' && e.name != _envName ? BorderSide(color: c.badLine) : null,
                      labelStyle: TextStyle(
                        color: e.name == _envName ? c.accentInk : (e.kind == 'prod' ? c.bad : c.ink),
                        fontWeight: e.kind == 'prod' ? FontWeight.w600 : FontWeight.w500,
                      ),
                      onSelected: (_) => setState(() {
                        _envName = e.name;
                        _clearSecret();
                      }),
                    ),
                ],
              ),
            ),
          ],
          fieldError(show('scope')),

          // Which secret.
          if (secretsAsync != null) ...[
            const SectionLabel('Secret'),
            secretsAsync.when(
              loading: () => const Padding(padding: EdgeInsets.all(Sb.pad), child: LinearProgressIndicator()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
                child: e is ApiError && e.status == 404
                    ? const Text('You can\'t request secrets in this environment.')
                    : ErrorBanner(e, title: 'Couldn\'t load the secrets.'),
              ),
              data: (list) => list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: Sb.pad),
                      child: Text('No secrets you can read are bound to this environment.'),
                    )
                  : RadioGroup<String>(
                      groupValue: _secretRef,
                      onChanged: (v) => setState(() {
                        _clearSecret();
                        _secretRef = v;
                      }),
                      child: Column(
                        children: [
                          for (final s in list)
                            RadioListTile<String>(
                              value: s.ref,
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                              title: Text(s.ref, style: t.bodyMedium!.copyWith(fontFamily: Sb.mono, fontSize: 14)),
                              subtitle: Text(
                                s.allKeys ? 'All keys' : '${s.keys.length} key${s.keys.length == 1 ? '' : 's'}',
                                style: t.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
            fieldError(show('secret')),
          ],

          // Which keys.
          if (secret != null) ...[
            const SectionLabel('Keys'),
            if (secret.allKeys)
              RadioGroup<bool>(
                groupValue: _allKeys,
                onChanged: (v) => setState(() => _allKeys = v ?? true),
                child: const Column(
                  children: [
                    RadioListTile(value: true, dense: true, title: Text('All keys in this secret')),
                    RadioListTile(value: false, dense: true, title: Text('Only these keys')),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in secret.keys)
                      FilterChip(
                        label: Text(
                          k,
                          style: TextStyle(
                            fontFamily: Sb.mono,
                            fontSize: 13.5,
                            color: _picked.contains(k) ? c.accentInk : c.ink,
                          ),
                        ),
                        selected: _picked.contains(k),
                        onSelected: (on) => setState(() => on ? _picked.add(k) : _picked.remove(k)),
                      ),
                  ],
                ),
              ),
            if (secret.allKeys && !_allKeys)
              Padding(
                padding: const EdgeInsets.fromLTRB(Sb.pad, 4, Sb.pad, 0),
                child: TextField(
                  controller: _typedKeys,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(fontFamily: Sb.mono, fontSize: 14),
                  decoration: const InputDecoration(hintText: 'DB_USERNAME, DB_PASSWORD'),
                ),
              ),
            fieldError(show('keys')),
          ],

          // Why.
          const SectionLabel('Why'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
            child: TextField(
              controller: _why,
              minLines: 3,
              maxLines: 6,
              maxLength: whyMax,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What are you doing, and why do you need these keys?',
                counterText: '',
              ),
            ),
          ),
          fieldError(show('why')),

          if (_serverError != null && _serverError!.field == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Sb.pad, 16, Sb.pad, 0),
              child: Notice(tone: Tone.bad, title: 'Not sent.', child: Text(_serverError!.text)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 10, Sb.pad, 10),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.border)),
          ),
          child: FilledButton(onPressed: _busy ? null : send, child: Text(_busy ? 'Sending…' : 'Send request')),
        ),
      ),
    );
  }
}

/// The api's refusals in words, as the console writes them, tied to the
/// field they're about where there is one.
({String? field, String text}) submitError(Object e) {
  if (e is! ApiError) return (field: null, text: '$e');
  return switch (e.code) {
    'out_of_scope_project' => (
      field: 'secret',
      text:
          'You can\'t request this secret here: your role doesn\'t cover this project, or the secret isn\'t bound to it in this environment.',
    ),
    'out_of_scope_op' => (field: 'secret', text: 'This secret\'s binding doesn\'t allow reads in this environment.'),
    'out_of_scope_key' => (field: 'keys', text: 'One or more keys are outside the keys this secret allows.'),
    _ => (field: null, text: e.display),
  };
}
