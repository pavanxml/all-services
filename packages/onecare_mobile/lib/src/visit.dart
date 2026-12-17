part of 'app.dart';

class _ServiceBanner extends StatelessWidget {
  const _ServiceBanner(this.item, {required this.caption, this.description});
  final Data item;
  final String caption;
  final String? description;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: ocean,
        borderRadius: BorderRadius.circular(24),
        boxShadow: softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -78,
            top: -125,
            child: Container(
              width: 252,
              height: 252,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x0941e9d3),
                border: Border.all(color: const Color(0x343ecfb4)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        caption,
                        style: const TextStyle(
                          color: gold,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .5,
                        ),
                      ),
                    ),
                    if (item['status'] != null) pill(item['status'] as String),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          strong(
                            (item['service_name'] ?? item['name']) as String,
                            size: 23,
                            color: Colors.white,
                          ),
                          const SizedBox(height: 7),
                          if (description != null)
                            Text(
                              description!,
                              style: const TextStyle(
                                color: seafoam,
                                height: 1.45,
                                fontSize: 13,
                              ),
                            ),
                          if (item['scheduled_at'] != null)
                            detailLine(
                              Icons.calendar_today_outlined,
                              "${ist(item['scheduled_at'] as String)} IST",
                              color: seafoam,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: ServiceArt(
                        item['category_id'] as String,
                        service: (item['service_id'] ?? item['id']) as String,
                        size: 56,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VisitTrack extends StatelessWidget {
  const _VisitTrack(this.item);
  final Data item;
  @override
  Widget build(BuildContext context) {
    final delivery = item['order_lines'] != null;
    final steps = [
      (
        'requested',
        Icons.event_note_rounded,
        delivery ? 'Order placed' : 'Request received',
      ),
      (
        'assigned',
        Icons.person_outline_rounded,
        delivery ? 'Courier assigned' : 'Professional assigned',
      ),
      (
        'accepted',
        Icons.check_circle_outline_rounded,
        delivery ? 'Courier heading to pickup' : 'Visit confirmed',
      ),
      (
        'in_progress',
        delivery ? Icons.local_shipping_outlined : Icons.handyman_outlined,
        delivery ? 'Picked up · Out for delivery' : 'Service in progress',
      ),
      (
        'completed',
        Icons.task_alt_rounded,
        delivery ? 'Delivered' : 'Service completed',
      ),
    ];
    final index = steps.indexWhere((entry) => entry.$1 == item['status']);
    if (index < 0) return const SizedBox.shrink();
    return Tiles(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: strong('Booking progress', size: 17)),
              Text(
                '${index + 1} of 5',
                style: const TextStyle(
                  color: teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, step) in steps.indexed) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      color: i <= index ? teal : line,
                      height: 2.5,
                    ),
                  ),
                Tooltip(
                  message: step.$3,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= index ? teal : canvas,
                      border: Border.all(color: i <= index ? teal : line),
                      boxShadow: i == index
                          ? const [BoxShadow(color: seafoam, spreadRadius: 4)]
                          : null,
                    ),
                    child: Icon(
                      i < index ? Icons.check_rounded : step.$2,
                      color: i <= index ? Colors.white : muted,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              steps[index].$3,
              style: const TextStyle(
                color: teal,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
          if (index == 0 || item['assigned_name'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                index == 0
                    ? 'Awaiting assignment'
                    : "Assigned to ${item['assigned_name']}",
                style: const TextStyle(color: muted, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.net, required this.total, this.paid = false});
  final int net, total;
  final bool paid;
  @override
  Widget build(BuildContext context) {
    Widget charge(String name, int value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ),
          Text(inr(value), style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
    return Tiles(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long_outlined, color: teal, size: 20),
              const SizedBox(width: 8),
              Expanded(child: strong('Price details', size: 17)),
              if (paid) pill('paid'),
            ],
          ),
          const SizedBox(height: 5),
          charge('Service charge', net),
          charge('GST', total - net),
          const Divider(height: 22, color: line),
          Row(
            children: [
              Expanded(child: strong('Total incl. GST', size: 15)),
              strong(inr(total), size: 19, color: teal),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.now, required this.day, required this.select});
  final DateTime now;
  final DateTime? day;
  final ValueChanged<DateTime> select;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (int i = 0; i < 7; i++) tile(now.add(Duration(days: i)), i),
      ],
    ),
  );
  Widget tile(DateTime date, int i) {
    final active = DateUtils.isSameDay(day, date);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? teal : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: active ? teal : line),
        ),
        child: InkWell(
          key: Key('day-$i'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => select(date),
          child: Semantics(
            selected: active,
            label: DateFormat('EEEE, d MMMM').format(date),
            child: Container(
              constraints: const BoxConstraints(minWidth: 62),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              child: Column(
                children: [
                  Text(
                    i == 0 ? 'Today' : DateFormat('EEE').format(date),
                    style: TextStyle(
                      fontSize: 12,
                      color: active ? Colors.white : muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  strong(
                    '${date.day}',
                    size: 21,
                    color: active ? Colors.white : ink,
                  ),
                  Text(
                    DateFormat('MMM').format(date),
                    style: TextStyle(
                      fontSize: 11,
                      color: active ? Colors.white : muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _stepTitle(int number, String label) => Row(
  children: [
    CircleAvatar(
      radius: 14,
      backgroundColor: seafoam,
      child: strong('$number', size: 14, color: teal),
    ),
    const SizedBox(width: 9),
    Expanded(child: strong(label, size: 19)),
  ],
);

class _Profile extends StatelessWidget {
  const _Profile(this.actor, this.role);
  final Data actor;
  final Workspace role;
  @override
  Widget build(BuildContext context) {
    final name = actor['name'] as String;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((p) => p.characters.first.toUpperCase())
        .join();
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: ocean,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: seafoam,
                radius: 26,
                child: strong(initials, color: teal, size: 18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      role.label.toUpperCase(),
                      style: const TextStyle(
                        color: gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    strong(name, size: 21, color: Colors.white),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Colors.white24),
          detailLine(
            Icons.mail_outline_rounded,
            actor['email'] as String,
            color: Colors.white,
          ),
          if (actor['city_id'] != null)
            detailLine(
              Icons.location_on_outlined,
              titleCase(actor['city_id'] as String),
              color: seafoam,
            ),
        ],
      ),
    );
  }
}
