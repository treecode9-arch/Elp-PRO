import 'dart:async';
import 'package:flutter/material.dart';
import '../services/places_autocomplete_service.dart';

class AddressAutocompleteField extends StatefulWidget {
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String labelText;
  final String country;

  const AddressAutocompleteField({
    super.key,
    required this.controller,
    this.validator,
    this.labelText = 'Adresse *',
    this.country = 'sn',
  });

  @override
  State<AddressAutocompleteField> createState() =>
      _AddressAutocompleteFieldState();
}

class _AddressAutocompleteFieldState extends State<AddressAutocompleteField> {
  List<PlaceSuggestion> _suggestions = [];
  Timer? _debounce;
  final _focusNode = FocusNode();
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  bool _suggestionJustSelected = false;

  void _onFocusChanged() {
    if (!_focusNode.hasFocus && !_suggestionJustSelected) {
      // Delay to allow tap on suggestion to register before hiding
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted && !_focusNode.hasFocus && !_suggestionJustSelected) {
          setState(() => _suggestions = []);
        }
      });
    }
  }

  Future<void> _onChanged(String input) async {
    if (_suggestionJustSelected) return;
    _debounce?.cancel();
    if (input.length < 3) {
      setState(() => _suggestions = []);
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _isSearching = true);
      final results = await fetchPlaceSuggestions(input, country: widget.country);
      if (mounted && !_suggestionJustSelected) {
        setState(() {
          _suggestions = results;
          _isSearching = false;
        });
      }
    });
  }

  void _selectSuggestion(PlaceSuggestion suggestion) {
    _suggestionJustSelected = true;
    _debounce?.cancel();
    widget.controller.text = suggestion.description;
    _focusNode.unfocus();
    setState(() {
      _suggestions = [];
      _isSearching = false;
    });
    // Reset flag after enough time for focus-change and onChanged to settle
    Future.delayed(const Duration(milliseconds: 500), () {
      _suggestionJustSelected = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.labelText,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF636366),
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: widget.controller,
                focusNode: _focusNode,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: Colors.black,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF2F2F7),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isSearching)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (widget.controller.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded,
                              size: 18, color: Color(0xFFAEAEB2)),
                          onPressed: () {
                            widget.controller.clear();
                            setState(() => _suggestions = []);
                          },
                        ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFD32F2F)),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide:
                        const BorderSide(color: Color(0xFFD32F2F), width: 1.5),
                  ),
                  isDense: true,
                  hintText: 'Rechercher une adresse',
                  hintStyle: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFFAEAEB2),
                  ),
                ),
                onChanged: _onChanged,
                validator: widget.validator,
              ),
            ],
          ),
        ),
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
                border: Border.all(color: const Color(0xFFE2E2E7), width: 0.5),
              ),
              constraints: const BoxConstraints(maxHeight: 200),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _suggestions.map((s) {
                      return InkWell(
                        onTap: () => _selectSuggestion(s),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 20, color: Color(0xFF8E8E93)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  s.description,
                                  style: const TextStyle(fontSize: 14),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
