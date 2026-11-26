import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GamePage extends StatefulWidget {
  final bool isContinue;
  const GamePage({super.key, required this.isContinue});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  static const List<String> _allGoods = [
    'Silk',
    'Spices',
    'Tea',
    'Porcelain',
    'Amber',
  ];

  bool _isLoading = true;
  bool _isGameOver = false;

  dynamic _difficulties;
  dynamic _mapData;
  dynamic _tradesData;

  String _difficulty = 'Easy';
  int _coins = 0;
  int _daysLeft = 0;
  String _currentCity = '';
  String _targetCity = '';
  int _playerRow = 0;
  int _playerCol = 0;
  Map<String, int> _inventory = {};
  Map<String, int> _targetGoods = {};

  @override
  void initState() {
    super.initState();
    _initGame();
  }

  Future<void> _initGame() async {
    final prefs = await SharedPreferences.getInstance();
    _difficulty = prefs.getString('difficulty') ?? 'Easy';

    final diffRaw = await rootBundle.loadString(
      'assets/data/difficulties.json',
    );
    final mapRaw = await rootBundle.loadString('assets/data/map.json');
    final tradesRaw = await rootBundle.loadString('assets/data/trades.json');

    _difficulties = jsonDecode(diffRaw);
    _mapData = jsonDecode(mapRaw);
    _tradesData = jsonDecode(tradesRaw);

    if (widget.isContinue) {
      final savedRaw = prefs.getString('saved_game');
      if (savedRaw != null) {
        final saved = jsonDecode(savedRaw) as Map<String, dynamic>;
        _difficulty = saved['difficulty'] ?? _difficulty;
        _coins = saved['coins'] ?? 0;
        _daysLeft = saved['daysLeft'] ?? 0;
        _currentCity = saved['currentCity'] ?? '';
        _playerRow = saved['playerRow'] ?? 0;
        _playerCol = saved['playerCol'] ?? 0;
        _inventory = Map<String, int>.from(saved['inventory'] ?? {});
      }
    }

    final diffConfig = _difficulties[_difficulty];
    _targetCity = diffConfig['targetCity'];
    _targetGoods = Map<String, int>.from(diffConfig['targetGoods']);

    if (!widget.isContinue) {
      _coins = diffConfig['coins'];
      _daysLeft = diffConfig['days'];
      _currentCity = diffConfig['startCity'];
      _inventory = Map<String, int>.from(diffConfig['initialGoods']);

      final cities = _mapData['cities'] as List<dynamic>;
      final startCityData = cities.firstWhere((c) => c['name'] == _currentCity);
      _playerRow = startCityData['row'];
      _playerCol = startCityData['col'];
      await _saveGame();
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _saveGame() async {
    if (_isGameOver) return;
    final prefs = await SharedPreferences.getInstance();

    final saveData = {
      'difficulty': _difficulty,
      'coins': _coins,
      'daysLeft': _daysLeft,
      'currentCity': _currentCity,
      'playerRow': _playerRow,
      'playerCol': _playerCol,
      'inventory': _inventory,
    };

    await prefs.setString('saved_game', jsonEncode(saveData));
  }

  bool _isMountain(int row, int col) {
    final mountains = _mapData['mountains'] as List<dynamic>;
    return mountains.any((pos) => pos[0] == row && pos[1] == col);
  }

  bool _isSea(int row, int col) {
    final seas = _mapData['seas'] as List<dynamic>;
    return seas.any((pos) => pos[0] == row && pos[1] == col);
  }

  Map<String, dynamic>? _getCityDataAt(int row, int col) {
    final cities = _mapData['cities'] as List<dynamic>;
    for (final city in cities) {
      if (city['row'] == row && city['col'] == col) {
        return city as Map<String, dynamic>;
      }
    }
    return null;
  }

  // Проверка 6 соседей для гексагональной сетки со сдвигом нечётных рядов (odd-r)
  bool _isHexNeighbor(int row, int col) {
    final dr = row - _playerRow;
    final dc = col - _playerCol;
    if (dr == 0 && (dc == -1 || dc == 1)) return true;

    if (dr == -1 || dr == 1) {
      if (_playerRow.isEven) {
        return dc == -1 || dc == 0;
      } else {
        return dc == 0 || dc == 1;
      }
    }
    return false;
  }

  bool _canMoveTo(int row, int col) {
    if (_daysLeft <= 0 || _isGameOver) return false;
    if (!_isHexNeighbor(row, col)) return false;
    if (_isMountain(row, col) || _isSea(row, col)) return false;
    return true;
  }

  bool _hasReachedGoal() {
    if (_currentCity != _targetCity) return false;
    for (final entry in _targetGoods.entries) {
      if ((_inventory[entry.key] ?? 0) < entry.value) {
        return false;
      }
    }
    return true;
  }

  Future<void> _onHexTap(int row, int col) async {
    // Если нажали на город, в котором уже стоим — открываем рынок
    if (row == _playerRow && col == _playerCol && _currentCity.isNotEmpty) {
      _openMarketDialog();
      return;
    }

    if (!_canMoveTo(row, col)) return;

    final cityData = _getCityDataAt(row, col);

    setState(() {
      _playerRow = row;
      _playerCol = col;
      _daysLeft--;
      _currentCity = cityData?['name'] ?? '';
    });

    await _saveGame();

    if (_hasReachedGoal()) {
      _finishGame(isWin: true);
    } else if (_daysLeft <= 0) {
      _finishGame(isWin: false);
    } else if (_currentCity.isNotEmpty) {
      _openMarketDialog();
    }
  }

  Future<void> _finishGame({required bool isWin}) async {
    if (_isGameOver) return;
    _isGameOver = true;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_game');

    if (isWin) {
      final rawRecords = prefs.getString('records');
      final List<dynamic> records = rawRecords != null
          ? jsonDecode(rawRecords) as List<dynamic>
          : [];

      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      records.add({'difficulty': _difficulty, 'score': _coins, 'date': date});

      await prefs.setString('records', jsonEncode(records));
    }

    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(isWin ? 'Victory!' : 'Game Over'),
        content: Text(
          isWin
              ? 'You delivered all goods to $_targetCity with $_coins coins!'
              : 'You ran out of days before reaching $_targetCity with the required goods.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Back to Menu'),
          ),
        ],
      ),
    );

    if (mounted) {
      Navigator.pop(context);
    }
  }

  void _openInfoDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How to Play'),
        content: Text(
          '• Travel from Changan to $_targetCity before days run out.\n'
          '• Tap an adjacent hex to move (1 move = 1 day).\n'
          '• Mountains and seas cannot be crossed.\n'
          '• Enter cities to buy and sell goods and collect the Target Goods.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _openMarketDialog() {
    final cityTrades = _tradesData[_currentCity] as Map<String, dynamic>?;
    if (cityTrades == null) return;

    final buyMap = Map<String, dynamic>.from(cityTrades['buy'] ?? {});
    final sellMap = Map<String, dynamic>.from(cityTrades['sell'] ?? {});

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFFFFFBF2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Text(
                  '$_currentCity Market',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Icon(Icons.monetization_on, color: Colors.amber.shade700),
                const SizedBox(width: 4),
                Text('$_coins'),
              ],
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Buy Goods',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...buyMap.entries.map((entry) {
                      final good = entry.key;
                      final price = (entry.value as num).toInt();
                      final owned = _inventory[good] ?? 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$good — $price coins (have: $owned)',
                              ),
                            ),
                            ElevatedButton(
                              onPressed: _coins >= price
                                  ? () async {
                                      setState(() {
                                        _coins -= price;
                                        _inventory[good] = owned + 1;
                                      });
                                      setDialogState(() {});
                                      await _saveGame();
                                      if (_hasReachedGoal() && mounted) {
                                        Navigator.pop(ctx);
                                        _finishGame(isWin: true);
                                      }
                                    }
                                  : null,
                              child: const Text('Buy'),
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(height: 20),
                    const Text(
                      'Sell Goods',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...sellMap.entries.map((entry) {
                      final good = entry.key;
                      final price = (entry.value as num).toInt();
                      final owned = _inventory[good] ?? 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$good — $price coins (have: $owned)',
                              ),
                            ),
                            ElevatedButton(
                              onPressed: owned > 0
                                  ? () async {
                                      setState(() {
                                        _coins += price;
                                        _inventory[good] = owned - 1;
                                      });
                                      setDialogState(() {});
                                      await _saveGame();
                                    }
                                  : null,
                              child: const Text('Sell'),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Continue Journey'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFFCEBC2),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFCEBC2),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ЛЕВАЯ КОЛОНКА: логотип + Current Goods + Target Goods
              SizedBox(
                width: 245,
                child: Column(
                  children: [
                    // Логотип Silk Road Journey
                    SizedBox(
                      height: 82,
                      child: Image.asset(
                        'assets/images/logo.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'SILK ROAD',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: Colors.lightBlue.shade700,
                                letterSpacing: 1,
                              ),
                            ),
                            Text(
                              'JOURNEY',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.amber.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Карточка Current Goods
                    _buildGoodsCard(
                      title: 'Current Goods',
                      icon: Icons.backpack,
                      iconColor: Colors.deepOrange,
                      goods: _allGoods,
                      quantities: _inventory,
                    ),
                    const SizedBox(height: 14),

                    // Карточка Target Goods
                    _buildGoodsCard(
                      title: 'Target Goods',
                      icon: Icons.track_changes,
                      iconColor: Colors.red,
                      goods: _targetGoods.keys.toList(),
                      quantities: _targetGoods,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 20),

              // ПРАВАЯ КОЛОНКА: верхняя панель + гексагональная карта
              Expanded(
                child: Column(
                  children: [
                    // Верхняя панель: кнопки слева и плашка статуса справа
                    Row(
                      children: [
                        _buildOrangeSquareButton(
                          icon: Icons.reply,
                          onTap: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 10),
                        _buildOrangeSquareButton(
                          icon: Icons.info,
                          onTap: _openInfoDialog,
                        ),
                        if (_currentCity.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE89B1E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _openMarketDialog,
                            icon: const Icon(Icons.storefront, size: 18),
                            label: Text('$_currentCity Market'),
                          ),
                        ],
                        const Spacer(),
                        // Белая капсула статуса (Сложность | Монеты | Дни)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x22B8860B),
                                offset: Offset(0, 3),
                                blurRadius: 0,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.emoji_events,
                                color: Colors.amber.shade600,
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _difficulty,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF5C4A32),
                                ),
                              ),
                              _buildStatusDivider(),
                              Icon(
                                Icons.monetization_on,
                                color: Colors.amber.shade600,
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$_coins',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF5C4A32),
                                ),
                              ),
                              _buildStatusDivider(),
                              const Icon(
                                Icons.calendar_today,
                                color: Colors.redAccent,
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$_daysLeft',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF5C4A32),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Гексагональная карта 7x11
                    Expanded(child: _buildHexMap()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusDivider() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      width: 1,
      height: 20,
      color: Colors.grey.shade300,
    );
  }

  Widget _buildOrangeSquareButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFFE89B1E),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [
            BoxShadow(
              color: Color(0xFFBD780C),
              offset: Offset(0, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }

  Widget _buildGoodsCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<String> goods,
    required Map<String, int> quantities,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22B8860B),
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 22),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF5C4A32),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: goods.map((good) {
              final count = quantities[good] ?? 0;
              return Container(
                width: 66,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBF3E4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Center(
                          child: SizedBox(
                            height: 30,
                            width: 30,
                            child: Image.asset(
                              'assets/images/${good.toLowerCase()}.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                _fallbackGoodIcon(good),
                                color: Colors.brown.shade600,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          good,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6E583B),
                          ),
                        ),
                      ],
                    ),
                    // Красный бейдж количества в правом верхнем углу
                    Positioned(
                      top: -4,
                      right: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD93829),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  IconData _fallbackGoodIcon(String good) {
    switch (good) {
      case 'Silk':
        return Icons.layers;
      case 'Spices':
        return Icons.grain;
      case 'Tea':
        return Icons.emoji_food_beverage;
      case 'Porcelain':
        return Icons.wine_bar;
      case 'Amber':
        return Icons.diamond;
      default:
        return Icons.inventory_2;
    }
  }

  Widget _buildHexMap() {
    final int rows = _mapData['rows'];
    final int cols = _mapData['cols'];

    return LayoutBuilder(
      builder: (context, constraints) {
        const double gap = 2.0;
        final double wByWidth =
            (constraints.maxWidth - gap * cols) / (cols + 0.5);
        final double wByHeight =
            (constraints.maxHeight - gap * rows) /
            (1.1547 * (1 + 0.75 * (rows - 1)));
        final double hexW = math.min(wByWidth, wByHeight);
        final double hexH = hexW * 1.1547;

        final double totalW = cols * (hexW + gap) + (hexW + gap) * 0.5;
        final double totalH = hexH + (rows - 1) * (hexH * 0.75 + gap);

        return Center(
          child: SizedBox(
            width: totalW,
            height: totalH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (int r = 0; r < rows; r++)
                  for (int c = 0; c < cols; c++)
                    _buildHexTile(
                      row: r,
                      col: c,
                      hexW: hexW,
                      hexH: hexH,
                      gap: gap,
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHexTile({
    required int row,
    required int col,
    required double hexW,
    required double hexH,
    required double gap,
  }) {
    final double left = col * (hexW + gap) + (row.isOdd ? (hexW + gap) / 2 : 0);
    final double top = row * (hexH * 0.75 + gap);

    final bool isPlayer = row == _playerRow && col == _playerCol;
    final bool mountain = _isMountain(row, col);
    final bool sea = _isSea(row, col);
    final cityData = _getCityDataAt(row, col);
    final bool reachable = _canMoveTo(row, col);

    Color fillColor = const Color(0xFFF6D24A); // Жёлтый песок как на макете
    if (sea) {
      fillColor = const Color(0xFF39B5F5); // Голубое море как на макете
    } else if (mountain) {
      fillColor = const Color(0xFF9C7248);
    }

    return Positioned(
      left: left,
      top: top,
      width: hexW,
      height: hexH,
      child: GestureDetector(
        onTap: () => _onHexTap(row, col),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size(hexW, hexH),
              painter: _HexagonPainter(
                fillColor: fillColor,
                borderColor: reachable ? Colors.green.shade600 : Colors.white,
                borderWidth: reachable ? 2.5 : 1.8,
              ),
            ),
            if (mountain)
              Image.asset(
                'assets/images/mountain.png',
                width: hexW * 0.72,
                height: hexH * 0.72,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    Icon(Icons.terrain, color: Colors.white, size: hexW * 0.5),
              ),
            if (cityData != null)
              Image.asset(
                'assets/images/${cityData['image']}',
                width: hexW * 0.78,
                height: hexH * 0.78,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.location_city,
                  color: Colors.brown.shade800,
                  size: hexW * 0.45,
                ),
              ),
            if (cityData != null)
              Positioned(
                top: -6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    cityData['name'],
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFD98218),
                    ),
                  ),
                ),
              ),
            if (isPlayer)
              Image.asset(
                'assets/images/camel.png',
                width: hexW * 0.65,
                height: hexH * 0.65,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: Colors.deepOrange,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.pets,
                    color: Colors.white,
                    size: hexW * 0.32,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HexagonPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;

  _HexagonPainter({
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w * 0.5, 0)
      ..lineTo(w, h * 0.25)
      ..lineTo(w, h * 0.75)
      ..lineTo(w * 0.5, h)
      ..lineTo(0, h * 0.75)
      ..lineTo(0, h * 0.25)
      ..close();

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _HexagonPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.borderWidth != borderWidth;
  }
}
