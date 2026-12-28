import 'package:flutter/material.dart';

import '../models/leave_application.dart';
import '../services/admin_service.dart';
import '../theme.dart';
import '../widgets/header_card.dart';
import '../widgets/leave_status.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _formKey = GlobalKey<FormState>();
  final _adminService = AdminService();

  // Controllers for Add User
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  // State
  String _selectedDepartment = 'CSE';
  String _selectedTitle = 'Faculty';
  bool _isLoading = false;
  int _tab = 0;
  String _search = '';

  late Future<List<List<Map<String, dynamic>>>> _usersAndApplications;
  late Future<List<Map<String, dynamic>>> _applicationsFuture;

  final List<String> _departments = ['CSE', 'ECE', 'IT', 'MECH', 'CIVIL', 'EEE', 'Administration'];
  final List<String> _titles = ['Faculty', 'HOD', 'Principal', 'Registrar', 'Admin'];

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    if (!mounted) return;
    setState(() {
      _applicationsFuture = _adminService.fetchAllApplications();
      // ignore(): tabs that aren't open yet show the error once they are
      _usersAndApplications = Future.wait([_adminService.fetchUsers(), _applicationsFuture])..ignore();
    });
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await _adminService.createUser(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        phone: _phoneController.text.trim(),
        title: _selectedTitle,
        department: _selectedDepartment,
      );
      if (mounted) {
        showMessage(context, '${_nameController.text.trim()} was added and can sign in now.');
        _nameController.clear();
        _emailController.clear();
        _passwordController.clear();
        _phoneController.clear();
        _refreshAll();
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Not added. $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDeleteUser(Map<String, dynamic> user) async {
    final sure = await confirm(
      context,
      title: "Delete ${user['name'] ?? 'this person'}?",
      text: 'They can no longer sign in. You cannot undo this.',
      action: 'Delete',
      danger: true,
    );
    if (!sure) return;
    try {
      await _adminService.deleteUser(user['uid']);
      if (mounted) showMessage(context, "${user['name'] ?? 'The account'} was deleted.");
    } catch (e) {
      if (mounted) showMessage(context, 'Not deleted. $e');
    }
    _refreshAll();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: HeaderCard.me(),
        body: IndexedStack(
          index: _tab,
          children: [_buildOverview(), _buildStaff(), _buildAddStaff()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (tab) => setState(() => _tab = tab),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.space_dashboard_rounded), label: 'Overview'),
            NavigationDestination(icon: Icon(Icons.people_rounded), label: 'Staff'),
            NavigationDestination(icon: Icon(Icons.person_add_rounded), label: 'Add staff'),
          ],
        ),
      );

  Widget _page(List<Widget> children) => RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: children,
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: Theme.of(context).textTheme.titleLarge),
      );

  static const _loading = Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));

  Widget _loadError() => Panel(
        child: Notice('Could not load the data.', 'Check your internet connection.', onAction: _refreshAll),
      );

  Widget _buildOverview() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _applicationsFuture,
        builder: (context, snapshot) {
          final apps = snapshot.data?.map(LeaveApplication.fromJson).toList();
          // Registrars' own requests are assigned to the admin
          final mine = apps?.where((app) => app.isPending && app.level == 100).length ?? 0;
          return _page([
            _buildReviewLink(mine),
            const SizedBox(height: 12),
            if (snapshot.hasError)
              _loadError()
            else if (apps == null)
              _loading
            else ...[
              _buildCounts(apps),
              const SizedBox(height: 28),
              _heading('Latest requests'),
              Panel(
                child: Column(
                  children: [
                    if (apps.isEmpty) const Notice('No requests yet', 'They appear here once staff send them.'),
                    for (final (i, app) in apps.take(10).indexed) ...[
                      if (i > 0) const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(app.name ?? 'Unknown', style: Theme.of(context).textTheme.titleMedium),
                            Text(
                              ['${app.type} leave', ?app.dates].join(', '),
                              style: const TextStyle(color: Brand.muted),
                            ),
                            const SizedBox(height: 6),
                            LeaveStatus(app),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ]);
        },
      );

  Widget _buildReviewLink(int waiting) => Material(
        color: Brand.seal,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          textColor: Colors.white,
          iconColor: Colors.white,
          title: const Text('Review requests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          subtitle: Text(
            waiting == 0 ? 'Nothing is waiting for you' : '$waiting waiting for you',
            style: const TextStyle(color: Color(0xFFD6DFFA)),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 28),
          onTap: () async {
            await Navigator.pushNamed(context, '/authority');
            _refreshAll();
          },
        ),
      );

  Widget _buildCounts(List<LeaveApplication> apps) => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _usersAndApplications,
        builder: (context, snapshot) {
          final text = Theme.of(context).textTheme;
          Widget count(String label, int? value) => Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${value ?? '–'}', style: text.titleLarge),
                    Text(label, style: const TextStyle(color: Brand.muted)),
                  ],
                ),
              );
          return Panel(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                count('Staff', snapshot.data?[0].length),
                count('Requests', apps.length),
                count('Waiting', apps.where((app) => app.isPending).length),
              ],
            ),
          );
        },
      );

  Widget _buildStaff() => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _usersAndApplications,
        builder: (context, snapshot) {
          if (snapshot.hasError) return _page([_heading('Staff'), _loadError()]);
          if (!snapshot.hasData) return _page([_heading('Staff'), _loading]);

          final [users, apps] = snapshot.data!;
          final words = _search.toLowerCase().split(' ');
          final found = users.where((u) {
            final text = '${u['name']} ${u['title']} ${u['dept']} ${u['phone']}'.toLowerCase();
            return words.every(text.contains);
          }).toList();

          return _page([
            _heading('Staff'),
            TextField(
              onChanged: (text) => setState(() => _search = text.trim()),
              decoration: const InputDecoration(
                hintText: 'Search by name, title or department',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                children: [
                  if (found.isEmpty) const Notice('No one found', 'Check the spelling, or search by department.'),
                  for (final (i, u) in found.indexed) ...[
                    if (i > 0) const Divider(),
                    _buildPerson(u, apps.where((a) => a['faculty_id'] == u['uid']).length),
                  ],
                ],
              ),
            ),
          ]);
        },
      );

  Widget _buildPerson(Map<String, dynamic> user, int requests) {
    final name = (user['name'] ?? '') as String;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      title: Text(name.isEmpty ? 'No name' : name, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(
        '${[user['title'], user['dept']].whereType<String>().join(', ')}\n'
        '${requests == 1 ? '1 request' : '$requests requests'}',
        style: const TextStyle(color: Brand.muted),
      ),
      onTap: () => _showEditDialog(user),
      trailing: PopupMenuButton<VoidCallback>(
        tooltip: 'Options for $name',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(value: () => _showEditDialog(user), child: const Text('Edit')),
          PopupMenuItem(
            value: () => _handleDeleteUser(user),
            child: const Text('Delete', style: TextStyle(color: Brand.rose)),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(Map<String, dynamic> user) {
    final nameCtrl = TextEditingController(text: user['name']);
    final phoneCtrl = TextEditingController(text: user['phone']);
    String? dept = user['dept'];
    String? title = user['title'];
    bool saving = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit staff member'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full name')),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone number'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: dept,
                  isExpanded: true,
                  style: Theme.of(context).textTheme.bodyLarge,
                  // The current value must be in the list or Flutter crashes
                  items: {..._departments, ?dept}.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                  onChanged: (v) => setDialogState(() => dept = v),
                  decoration: const InputDecoration(labelText: 'Department'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: title,
                  isExpanded: true,
                  style: Theme.of(context).textTheme.bodyLarge,
                  items: {..._titles, ?title}.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setDialogState(() => title = v),
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving ? null : () async {
                setDialogState(() => saving = true);
                try {
                  await _adminService.updateUser(user['uid'], {
                    'name': nameCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                    'dept': dept,
                    'title': title,
                  });
                  if (context.mounted) Navigator.pop(context);
                  if (!mounted) return;
                  showMessage(this.context, 'Changes saved.');
                  _refreshAll();
                } catch (e) {
                  if (!context.mounted) return;
                  setDialogState(() => saving = false);
                  showMessage(context, 'Not saved. $e');
                }
              },
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddStaff() {
    const gap = SizedBox(height: 16);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading('Add a staff member'),
            _field(_nameController, 'Full name', capitalization: TextCapitalization.words),
            gap,
            _field(_phoneController, 'Phone number',
                helper: 'They sign in with this number',
                keyboard: TextInputType.phone,
                check: (v) => v.replaceAll(RegExp(r'\D'), '').length < 10 ? 'Enter all 10 digits' : null),
            gap,
            _field(_emailController, 'Email address',
                keyboard: TextInputType.emailAddress,
                check: (v) => v.contains('@') ? null : 'Enter a full email address'),
            gap,
            // Shown as typed: the admin has to pass it on
            _field(_passwordController, 'First password',
                helper: 'At least 6 characters. Tell them this password.',
                check: (v) => v.length < 6 ? 'Use at least 6 characters' : null),
            gap,
            _choice('Title', _selectedTitle, _titles, (v) => _selectedTitle = v),
            gap,
            _choice('Department', _selectedDepartment, _departments, (v) => _selectedDepartment = v),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _isLoading ? null : _handleRegister,
              child: _isLoading
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 3, semanticsLabel: 'Adding'),
                    )
                  : const Text('Add staff member'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? helper,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    String? Function(String)? check,
  }) =>
      TextFormField(
        controller: controller,
        keyboardType: keyboard,
        textCapitalization: capitalization,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: label, helperText: helper),
        validator: (v) {
          final text = (v ?? '').trim();
          return text.isEmpty ? 'Fill this in' : check?.call(text);
        },
      );

  Widget _choice(String label, String value, List<String> items, ValueChanged<String> onChanged) =>
      DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        items: [for (final item in items) DropdownMenuItem(value: item, child: Text(item))],
        onChanged: (v) => setState(() => onChanged(v!)),
        decoration: InputDecoration(labelText: label),
      );
}
