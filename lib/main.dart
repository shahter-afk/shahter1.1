import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const ShahterApp());

class Item {
  final String name;
  final double base; // цена первой штуки
  final double cps;  // сколько угля в секунду даёт
  const Item(this.name, this.base, this.cps);
}

const items = [
  Item('Лопата', 15, 0.1),
  Item('Отбойник', 100, 1),
  Item('Тачка', 600, 5),
  Item('Конвейер', 4000, 25),
  Item('БелАЗ 7540', 20000, 130),
  Item('Драглайн ЭШ-10', 120000, 750),
  Item('Бульдозер ЧЕТРА', 700000, 4000),
  Item('Экскаватор Hitachi', 4000000, 27000),
  Item('Роторный комбайн', 25000000, 160000),
  Item('Шагающий экскаватор', 150000000, 1000000),
];

String fmt(double v) {
  if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(1)} млрд';
  if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(1)} млн';
  if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)} тыс';
  return v.toStringAsFixed(0);
}

class ShahterApp extends StatelessWidget {
  const ShahterApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Шахтёр',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const PitScreen(),
    );
  }
}

class PitScreen extends StatefulWidget {
  const PitScreen({super.key});
  @override
  State<PitScreen> createState() => _PitScreenState();
}

class _PitScreenState extends State<PitScreen> {
  double coal = 0;
  int tapPower = 1;
  int tapLevel = 0;
  List<int> counts = List.filled(items.length, 0);
  Timer? timer;
  int ticks = 0;

  double get cps {
    double s = 0;
    for (var i = 0; i < items.length; i++) {
      s += counts[i] * items[i].cps;
    }
    return s;
  }

  double cost(int i) => items[i].base * pow(1.15, counts[i]);
  double tapCost() => 1000 * pow(2, tapLevel);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('save');
    if (raw != null) {
      final d = jsonDecode(raw);
      setState(() {
        coal = (d['coal'] as num).toDouble();
        tapPower = d['tap'] as int;
        tapLevel = d['tapLevel'] as int;
        counts = (d['counts'] as List).map((e) => e as int).toList();
        while (counts.length < items.length) counts.add(0);
        // офлайн-доход: 50% от добычи, максимум за 12 часов
        final last = DateTime.parse(d['time'] as String);
        final mins = DateTime.now().difference(last).inMinutes;
        coal += min(cps * mins * 60 * 0.5, cps * 12 * 3600 * 0.5);
      });
    }
    timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      ticks++;
      setState(() => coal += cps / 10);
      if (ticks % 50 == 0) _save(); // сохранение раз в 5 секунд
    });
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('save', jsonEncode({
      'coal': coal,
      'tap': tapPower,
      'tapLevel': tapLevel,
      'counts': counts,
      'time': DateTime.now().toIso8601String(),
    }));
  }

  void tap() {
    setState(() => coal += tapPower);
  }

  void buy(int i) {
    final c = cost(i);
    if (coal < c) return;
    setState(() {
      coal -= c;
      counts[i] += 1;
    });
    _save();
  }

  void buyTap() {
    final c = tapCost();
    if (coal < c) return;
    setState(() {
      coal -= c;
      tapLevel += 1;
      tapPower *= 2;
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Шахтёр')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text('${fmt(coal)} угля',
                    style: Theme.of(context).textTheme.headlineMedium),
                Text('${fmt(cps)} угля/сек  ·  тап +$tapPower'),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: GestureDetector(
                onTap: tap,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    color: Colors.brown.shade800,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(blurRadius: 18, color: Colors.black45)
                    ],
                  ),
                  child: const Center(
                      child: Text('🪨', style: TextStyle(fontSize: 88))),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: ElevatedButton(
              onPressed: coal >= tapCost() ? buyTap : null,
              child: Text('Кирка: тап ×2 — ${fmt(tapCost())} угля'),
            ),
          ),
          SizedBox(
            height: 250,
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final c = cost(i);
                return ListTile(
                  title: Text('${items[i].name}  ×${counts[i]}'),
                  subtitle: Text('+${fmt(items[i].cps)}/сек'),
                  trailing: ElevatedButton(
                    onPressed: coal >= c ? () => buy(i) : null,
                    child: Text(fmt(c)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
