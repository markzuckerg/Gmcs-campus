import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v6_models.dart';
import '../services/campus_utilities_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Campus Buy/Sell & Lost-and-Found Board
/// Anonymous-until-DM marketplace for textbooks, stethoscopes, aprons & lost IDs.
/// ----------------------------------------------------------------------------
class CampusMarketplaceScreen extends StatefulWidget {
  const CampusMarketplaceScreen({
    super.key,
    required this.myUid,
    required this.myFakeName,
  });

  final String myUid;
  final String myFakeName;

  @override
  State<CampusMarketplaceScreen> createState() =>
      _CampusMarketplaceScreenState();
}

class _CampusMarketplaceScreenState extends State<CampusMarketplaceScreen> {
  final CampusUtilitiesService _service = CampusUtilitiesService();
  ListingKind _activeKind = ListingKind.buySell;

  void _openCreateListingSheet() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    final locCtrl = TextEditingController();
    String category = CampusUtilitiesService.listingCategories.first;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _activeKind == ListingKind.buySell
                      ? 'Post Item for Sale'
                      : 'Post Lost / Found Item',
                  style: display(22),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(category),
                  initialValue: category,
                  dropdownColor: C.surfaceElevated,
                  style: body(14, color: C.fg),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: CampusUtilitiesService.listingCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  style: body(15, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'Item title (e.g. BD Chaurasia Vol 1-3)',
                    hintStyle: body(13, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_activeKind == ListingKind.buySell)
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    style: body(15, color: C.fg),
                    decoration: InputDecoration(
                      hintText: 'Price in INR (0 for free)',
                      hintStyle: body(13, color: C.muted),
                      filled: true,
                      fillColor: C.surface2,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: locCtrl,
                  style: body(14, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'Pickup / Found spot (e.g. Central Canteen)',
                    hintStyle: body(13, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  style: body(14, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'Condition or details...',
                    hintStyle: body(13, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: C.brass,
                      foregroundColor: C.brassInk,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      if (titleCtrl.text.trim().length < 3) return;
                      await _service.createListing(
                        kind: _activeKind,
                        title: titleCtrl.text.trim(),
                        description: descCtrl.text.trim(),
                        category: category,
                        priceInr: int.tryParse(priceCtrl.text.trim()) ?? 0,
                        sellerName: widget.myFakeName,
                        locationHint: locCtrl.text.trim(),
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Publish Listing'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      descCtrl.dispose();
      priceCtrl.dispose();
      locCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Campus Board', style: display(24)),
        actions: [
          TextButton.icon(
            onPressed: _openCreateListingSheet,
            icon: Icon(Icons.add_box_outlined, color: C.brass, size: 18),
            label: Text('Post', style: body(14, color: C.brass)),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Buy & Sell')),
                    selected: _activeKind == ListingKind.buySell,
                    selectedColor: C.brass,
                    backgroundColor: C.surface,
                    labelStyle: body(
                      13,
                      color: _activeKind == ListingKind.buySell
                          ? C.brassInk
                          : C.fg,
                    ),
                    onSelected: (_) =>
                        setState(() => _activeKind = ListingKind.buySell),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Lost & Found')),
                    selected: _activeKind == ListingKind.lostFound,
                    selectedColor: C.brass,
                    backgroundColor: C.surface,
                    labelStyle: body(
                      13,
                      color: _activeKind == ListingKind.lostFound
                          ? C.brassInk
                          : C.fg,
                    ),
                    onSelected: (_) =>
                        setState(() => _activeKind = ListingKind.lostFound),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<CampusListing>>(
              stream: _service.watchListings(kind: _activeKind),
              builder: (context, snap) {
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return Center(
                    child: Text(
                      'No active listings yet.',
                      style: body(14, color: C.muted),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, idx) {
                    final item = items[idx];
                    final isMine = item.sellerUid == widget.myUid;
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: C.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(item.category.toUpperCase(),
                                  style: body(11, color: C.brass),),
                              const Spacer(),
                              if (item.kind == ListingKind.buySell)
                                Text(
                                  item.priceInr == 0
                                      ? 'FREE'
                                      : 'INR ${item.priceInr}',
                                  style: display(18, color: C.online),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(item.title, style: display(20)),
                          if (item.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(item.description,
                                style: body(13, color: C.muted),),
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Text(
                                '${item.sellerName}'
                                '${item.locationHint != null ? " • ${item.locationHint}" : ""}',
                                style: body(12, color: C.muted),
                              ),
                              const Spacer(),
                              if (isMine)
                                TextButton(
                                  onPressed: () =>
                                      _service.markListingResolved(item.id),
                                  child: Text('Mark Done',
                                      style: body(12, color: C.online),),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
