// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// Where the studies behind a target can be read: those of docs/RESEARCH.md,
/// "Sources of the targets". A test compares both. The app opens none of them.
abstract final class TargetSources {
  static const mifflin = 'https://pubmed.ncbi.nlm.nih.gov/2305711/';
  static const frankenfield = 'https://pubmed.ncbi.nlm.nih.gov/23631843/';
  static const efsa =
      'https://www.efsa.europa.eu/sites/default/files/2017_09_DRVs_summary_report.pdf';
  static const dgeEnergy =
      'https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Energie-2015.pdf';
  static const dgeProtein =
      'https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Protein-2021.pdf';
  static const slater = 'https://pmc.ncbi.nlm.nih.gov/articles/PMC6710320/';
  static const morton = 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/';
  static const who =
      'https://apps.who.int/nutrition/landscape/help.aspx?helpid=392&menu=0';
  static const aha =
      'https://omfellowship.org/wp-content/uploads/2018/12/2013-AHA-ACC-TOS-Guideline-for-the-Management.pdf';
  static const hall = 'https://pmc.ncbi.nlm.nih.gov/articles/PMC3880593';
  static const eu =
      'https://legislation.gov.uk/eur/2011/1169/annex/XIV/data.pdf';

  static const all = [
    mifflin,
    frankenfield,
    efsa,
    dgeEnergy,
    dgeProtein,
    slater,
    morton,
    who,
    aha,
    hall,
    eu,
  ];
}
