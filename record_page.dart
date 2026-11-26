import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key});

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  List _records = [];

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('records');
    if (raw != null) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded.cast();

      list.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
      setState(() {
        _records = list;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  icon: Icon(Icons.arrow_back),
                ),

                const SizedBox(height: 8),

                Text(
                  'Records',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600),
                ),
              ],
            ),

            Expanded(
              child: Center(
                child: Container(
                  width: 560,
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _records.isEmpty
                      ? const Text(
                          'No records yet',
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    '#',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),

                                Expanded(
                                  child: Text(
                                    'Difficulty',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'Gold',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'Date',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const Divider(),

                            SizedBox(
                              height: 220,
                              child: ListView.separated(
                                itemCount: _records.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 12),
                                itemBuilder: (context, index) {
                                  final item = _records[index];

                                  return Row(
                                    children: [
                                      SizedBox(
                                        width: 40,
                                        child: Text('${index + 1}'),
                                      ),
                                      Expanded(
                                        child: Text('${item['difficulty']}'),
                                      ),
                                      Expanded(child: Text('${item['score']}')),
                                      Expanded(child: Text('${item['date']}')),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
