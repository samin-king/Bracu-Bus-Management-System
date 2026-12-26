// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../state/booking_state.dart';
import '../theme/student_theme.dart';
import 'student_design.dart';

class SeatMap extends StatelessWidget {
  const SeatMap({
    super.key,
    required this.state,
    this.compact = false,
    this.inline = false,
    this.showStanding = true,
  });
  final BookingState state;
  final bool compact, inline, showStanding;
  Widget legend(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: StudentColors.border),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11)),
    ],
  );
  @override
  Widget build(BuildContext context) {
    if (compact)
      return _CompactSeatMap(
        state: state,
        inline: inline,
        showStanding: showStanding,
      );
    final data = state.availability!;
    Widget seatTile(int index) {
      final seat = data.seats[index];
      final selected = state.seat == seat['number'];
      final reserved = seat['state'] == 'Reserved';
      final booked = seat['state'] == 'Booked';
      final fill = selected
          ? StudentColors.blue
          : booked
          ? const Color(0xffe4e9ef)
          : reserved
          ? const Color(0xfff8e7ee)
          : Colors.white;
      final foreground = selected
          ? Colors.white
          : booked
          ? StudentColors.muted
          : reserved
          ? const Color(0xff98516e)
          : StudentColors.ink;
      return Semantics(
        selected: selected,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: fill,
            disabledBackgroundColor: fill,
            foregroundColor: foreground,
            disabledForegroundColor: foreground,
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            side: BorderSide(
              color: selected ? StudentColors.blue : StudentColors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: !state.busy && seat['selectable'] == true
              ? () => state.selectSeat(seat['number'] as int)
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.event_seat_outlined,
                size: 19,
              ),
              const SizedBox(height: 4),
              Text(
                '${seat['number']}\n${selected ? 'Selected' : seat['state']}',
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return StudentSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose your seat',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 5),
          Text('${data.trip.bus} · ${data.trip.route}'),
          Text('Departure ${data.trip.time} · Asia/Dhaka'),
          const SizedBox(height: 12),
          StudentNotice(
            data.open
                ? 'Booking open'
                : 'Booking closed. You may review your selection.',
            icon: data.open
                ? Icons.check_circle_outline
                : Icons.schedule_outlined,
          ),
          if (!data.genderKnown)
            const StudentNotice(
              'Profile gender unverified. Reserved seats and standing are unavailable.',
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              legend('Available', Colors.white),
              legend('Reserved', const Color(0xfff8e7ee)),
              legend('Booked', const Color(0xffe4e9ef)),
              legend('Selected', StudentColors.blue),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'FRONT OF BUS',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: StudentColors.muted, letterSpacing: 1.6),
              ),
              const Icon(
                Icons.sports_motorsports_outlined,
                color: StudentColors.muted,
                size: 24,
              ),
            ],
          ),
          const Divider(),
          ListView.builder(
            itemCount: (data.seats.length / 4).ceil(),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemBuilder: (context, row) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                height:
                    100 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < 4; column++) ...[
                      if (column > 0) SizedBox(width: column == 2 ? 26 : 7),
                      Expanded(
                        child: row * 4 + column < data.seats.length
                            ? seatTile(row * 4 + column)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (data.standing > 0)
            ChoiceChip(
              avatar: const Icon(Icons.accessibility_new_rounded, size: 19),
              label: Text('Standing · ${data.standing} available'),
              selected: state.standing,
              onSelected: state.busy ? null : (_) => state.selectStanding(),
            ),
          if (state.hasSelection)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                state.standing
                    ? 'Standing ticket selected'
                    : 'Seat ${state.seat} selected',
                style: const TextStyle(
                  color: StudentColors.blue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactSeatMap extends StatelessWidget {
  const _CompactSeatMap({
    required this.state,
    required this.inline,
    required this.showStanding,
  });
  final BookingState state;
  final bool inline, showStanding;
  @override
  Widget build(BuildContext context) {
    final data = state.availability!;
    Widget legend(String text, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: StudentColors.border),
          ),
        ),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 10)),
      ],
    );
    Widget seat(int index) {
      final item = data.seats[index];
      final selected = state.seat == item['number'];
      final reserved = item['state'] == 'Reserved',
          booked = item['state'] == 'Booked';
      final color = selected
          ? StudentColors.blue
          : booked
          ? const Color(0xffe4e9ef)
          : reserved
          ? const Color(0xfff8e7ee)
          : Colors.white;
      final ink = selected
          ? Colors.white
          : reserved
          ? const Color(0xff98516e)
          : StudentColors.ink;
      return Semantics(
        selected: selected,
        child: Tooltip(
          message:
              'Seat ${item['number']} · ${selected ? 'Selected' : item['state']}',
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              backgroundColor: color,
              disabledBackgroundColor: color,
              foregroundColor: ink,
              disabledForegroundColor: booked ? StudentColors.muted : ink,
              side: BorderSide(
                color: selected ? StudentColors.blue : StudentColors.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: state.busy || item['selectable'] != true
                ? null
                : () => state.selectSeat(item['number'] as int),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${item['number']}\n',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(
                    text: selected ? 'Selected' : '${item['state']}',
                    style: const TextStyle(fontSize: 9),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(height: 1.2),
            ),
          ),
        ),
      );
    }

    final rows = (data.seats.length / 4).ceil();
    final minHeight =
        ((inline ? 56 : 48) *
                MediaQuery.textScalerOf(context).scale(1).clamp(1, 2))
            .toDouble();
    Widget seatRows(double height) {
      if (rows == 0)
        return const Center(child: Text('No seats available for this trip.'));
      return ListView.builder(
        key: const Key('seat-rows'),
        shrinkWrap: inline,
        primary: false,
        physics: inline ? const NeverScrollableScrollPhysics() : null,
        padding: EdgeInsets.zero,
        itemCount: rows,
        itemBuilder: (context, row) => Padding(
          padding: EdgeInsets.only(bottom: row == rows - 1 ? 0 : 6),
          child: SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var col = 0; col < 4; col++) ...[
                  if (col > 0) SizedBox(width: col == 2 ? 26 : 7),
                  Expanded(
                    child: row * 4 + col < data.seats.length
                        ? seat(row * 4 + col)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            legend('Available', Colors.white),
            legend('Reserved', const Color(0xfff8e7ee)),
            legend('Booked', const Color(0xffe4e9ef)),
            legend('Selected', StudentColors.blue),
          ],
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'FRONT OF BUS',
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 1.4,
                color: StudentColors.muted,
              ),
            ),
            Icon(
              Icons.sports_motorsports_outlined,
              size: 18,
              color: StudentColors.muted,
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (inline)
          seatRows(minHeight)
        else
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final height = rows == 0
                    ? minHeight
                    : ((constraints.maxHeight - (rows - 1) * 6) / rows)
                          .clamp(minHeight, minHeight + 24)
                          .toDouble();
                return seatRows(height);
              },
            ),
          ),
        if (showStanding && data.standing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ChoiceChip(
                avatar: const Icon(Icons.accessibility_new_rounded, size: 18),
                label: Text('Standing · ${data.standing} available'),
                selected: state.standing,
                onSelected: state.busy ? null : (_) => state.selectStanding(),
              ),
            ),
          ),
        if (!data.genderKnown)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Profile gender unverified. Reserved seats and standing are unavailable.',
              style: TextStyle(fontSize: 11),
            ),
          ),
      ],
    );
  }
}
