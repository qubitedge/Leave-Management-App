import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../widgets/header_card.dart';
import 'login_screen.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _formKey = GlobalKey<FormState>();
  final _adminService = AdminService();
  final _authService = AuthService();

  // Controllers for Add User
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  // State
  String _selectedDepartment = 'CSE';
  String _selectedTitle = 'Faculty';
  bool _isLoading = false;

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

  void _refreshAll() {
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User Created!'), backgroundColor: Colors.green));
        _nameController.clear();
        _emailController.clear();
        _passwordController.clear();
        _phoneController.clear();
        _refreshAll();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDeleteUser(Map<String, dynamic> user) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete User'),
        content: Text('Are you sure you want to delete ${user['name']}? This action is permanent.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _adminService.deleteUser(user['uid']);
        _refreshAll();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not deleted: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final metadata = Supabase.instance.client.auth.currentUser?.userMetadata ?? {};
    final adminName = metadata['name'] ?? 'Admin';

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F7FB),
        // Registrars' own requests are assigned to the admin
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.pushNamed(context, '/authority'),
          icon: const Icon(Icons.pending_actions_rounded),
          label: const Text('Review requests'),
        ),
        body: Column(
          children: [
            HeaderCard(
              name: adminName,
              title: 'System Administrator',
              department: 'IT Cell',
              onLogout: () async {
                await _authService.signOut();
                if (context.mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
              },
            ),
            const TabBar(
              labelColor: Colors.indigo,
              unselectedLabelColor: Colors.grey,
              indicatorColor: Colors.indigo,
              tabs: [
                Tab(icon: Icon(Icons.analytics_outlined), text: 'Data'),
                Tab(icon: Icon(Icons.people_outline), text: 'Users'),
                Tab(icon: Icon(Icons.person_add_alt_1), text: 'Add'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAnalyticsTab(),
                  _buildUserManagementTab(),
                  _buildAddUserTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyticsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStatCard(),
          const SizedBox(height: 24),
          const Text("Recent Activity", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _applicationsFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) return _loadError();
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final apps = snapshot.data!;
              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: apps.length > 5 ? 5 : apps.length,
              itemBuilder: (context, i) {
                final app = apps[i];
                final faculty = app['faculty'] is List ? app['faculty'][0] : app['faculty'];
                return Card(
                  child: ListTile(
                    title: Text(faculty?['name'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text("${app['leave_type']} • At: ${_getLevelName(app['current_level'])}"),
                    trailing: _getStatusBadge(app['status'] ?? 'pending'),
                  ),
                );
              },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _loadError() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load the data.'),
            TextButton(onPressed: _refreshAll, child: const Text('Try again')),
          ],
        ),
      );

  Widget _buildStatCard() {
    return FutureBuilder(
      future: _usersAndApplications,
      builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final usersCount = snapshot.data![0].length;
        final appsCount = snapshot.data![1].length;
        
        return Row(
          children: [
            Expanded(child: _statItem("Total Users", usersCount.toString(), Icons.people, Colors.blue)),
            const SizedBox(width: 16),
            Expanded(child: _statItem("Applications", appsCount.toString(), Icons.description, Colors.orange)),
          ],
        );
      },
    );
  }

  Widget _statItem(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildUserManagementTab() {
    return FutureBuilder(
      future: _usersAndApplications,
      builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
        if (snapshot.hasError) return _loadError();
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final List<Map<String, dynamic>> users = List<Map<String, dynamic>>.from(snapshot.data![0]);
        final List<Map<String, dynamic>> allApps = List<Map<String, dynamic>>.from(snapshot.data![1]);

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 88), // clear of the button
          itemCount: users.length,
          itemBuilder: (context, i) {
            final u = users[i];
            final String name = u['name'] ?? '';
            final userApps = allApps.where((a) => a['faculty_id'] == u['uid']).toList();

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.indigo.shade50,
                  child: Text(name.isEmpty ? '?' : name[0], style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold)),
                ),
                title: Text(name.isEmpty ? 'Unnamed' : name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text("${u['title']} • ${u['dept']}\nSent: ${userApps.length} request(s)"),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showEditDialog(u)),
                    IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _handleDeleteUser(u)),
                  ],
                ),
              ),
            );
          },
        );
      },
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
          title: const Text("Edit User"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: "Full Name")),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: "Phone")),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: dept,
                  // The current value must be in the list or Flutter crashes
                  items: {..._departments, ?dept}.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                  onChanged: (v) => setDialogState(() => dept = v),
                  decoration: const InputDecoration(labelText: "Department"),
                ),
                DropdownButtonFormField<String>(
                  value: title,
                  items: {..._titles, ?title}.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setDialogState(() => title = v),
                  decoration: const InputDecoration(labelText: "Designation"),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            ElevatedButton(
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
                  if (mounted) _refreshAll();
                } catch (e) {
                  if (!context.mounted) return;
                  setDialogState(() => saving = false);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not saved: $e')));
                }
              },
              child: const Text("Save Changes"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddUserTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text("Create New Staff Account", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            _buildInputField(_nameController, "Full Name", Icons.person_outline),
            const SizedBox(height: 16),
            _buildInputField(_emailController, "Email Address", Icons.email_outlined),
            const SizedBox(height: 16),
            _buildInputField(_passwordController, "Initial Password", Icons.lock_outline, isPassword: true),
            const SizedBox(height: 16),
            _buildInputField(_phoneController, "Phone Number", Icons.phone_outlined),
            const SizedBox(height: 24),
            _buildDropdown("Designation", _selectedTitle, _titles, (v) => setState(() => _selectedTitle = v!)),
            const SizedBox(height: 16),
            _buildDropdown("Department", _selectedDepartment, _departments, (v) => setState(() => _selectedDepartment = v!)),
            const SizedBox(height: 32),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isLoading ? null : _handleRegister,
              child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("REGISTER USER"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField(TextEditingController controller, String label, IconData icon, {bool isPassword = false}) {
    return TextFormField(
      controller: controller,
      obscureText: isPassword,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.indigo),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white,
      ),
      validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
    );
  }

  Widget _buildDropdown(String label, String value, List<String> items, Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      items: items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: Colors.white),
    );
  }

  String _getLevelName(dynamic level) {
    if (level == 2 || level == "2") return 'HOD';
    if (level == 3 || level == "3") return 'Principal';
    if (level == 4 || level == "4") return 'Registrar';
    if (level == 100 || level == "100") return 'Admin';
    return 'Faculty';
  }

  Widget _getStatusBadge(String status) {
    Color color = Colors.orange;
    if (status.toLowerCase() == 'approved') color = Colors.green;
    if (status.toLowerCase() == 'rejected') color = Colors.red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(status.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}