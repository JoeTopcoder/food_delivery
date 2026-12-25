import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../data/duffel_service.dart';
import '../../../models/models.dart';

/// Opens the airport picker and resolves to the airport chosen, or null if
/// the sheet was dismissed.
Future<Airport?> showAirportSheet(
  BuildContext context, {
  required String title,
  required Airport selected,
}) => showModalBottomSheet<Airport>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  builder: (_) => AirportSheet(title: title, selected: selected),
);

/// Build the app's [Airport] model from a live Duffel place suggestion.
///
/// Only the IATA [code] and the display fields matter now that search runs on
/// Duffel — the mock timezone/geo fields are filled with neutral defaults.
Airport airportFromPlace(DuffelPlace p) => Airport(
  name: p.name ?? p.iataCode,
  fullName: p.name ?? p.iataCode,
  city: p.cityName ?? p.name ?? p.iataCode,
  code: p.iataCode,
  country: p.countryCode ?? '',
  region: WorldRegion.asia,
  lat: 0,
  lng: 0,
  utcOffset: Duration.zero,
);

/// Live airport/city picker, powered by Duffel's place suggestions.
class AirportSheet extends StatefulWidget {
  const AirportSheet({super.key, required this.title, required this.selected});

  final String title;
  final Airport selected;

  @override
  State<AirportSheet> createState() => _AirportSheetState();
}

class _AirportSheetState extends State<AirportSheet> {
  final DuffelService _duffel = DuffelService();
  String _query = '';
  List<DuffelPlace> _results = const [];
  bool _loading = false;
  String? _error;
  Timer? _debounce;
  int _reqId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    final q = value.trim();
    if (q.length < 2) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 320), () => _search(q));
  }

  Future<void> _search(String q) async {
    final id = ++_reqId;
    try {
      final places = await _duffel.placeSuggestions(q);
      if (!mounted || id != _reqId) return; // a newer query superseded this one
      setState(() {
        _results = places;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.trim().length >= 2;
    return AppSheet(
      title: widget.title,
      header: _SearchField(onChanged: _onChanged),
      children: [
        if (!searching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            child: Center(
              child: Text(
                'Type a city or airport name',
                style: TextStyle(color: AppColors.inkMuted, fontSize: 14),
              ),
            ),
          )
        else if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
            child: Center(child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.inkMuted))),
          )
        else if (_results.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('No places found', style: TextStyle(color: AppColors.inkMuted))),
          )
        else
          for (final p in _results)
            _PlaceRow(
              place: p,
              selected: p.iataCode == widget.selected.code,
              onTap: () => Navigator.of(context).pop(airportFromPlace(p)),
            ),
      ],
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.place, required this.selected, required this.onTap});
  final DuffelPlace place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCity = place.type == 'city';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                isCity ? Icons.location_city_rounded : Icons.flight_rounded,
                size: 20,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name ?? place.iataCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (place.cityName != null && place.cityName != place.name) place.cityName!,
                      if (isCity) 'All airports' else 'Airport',
                      if (place.countryCode != null) place.countryCode!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.canvas,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                place.iataCode,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                  color: selected ? Colors.white : AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: TextField(
        autofocus: true,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'City or airport (e.g. Kingston, KIN)',
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.inkMuted),
          filled: true,
          fillColor: AppColors.canvas,
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
