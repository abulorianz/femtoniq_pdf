/// What a file has that its pages do not keep in a new file.
///
/// Texts, pictures, links, bookmarks, notes and layers are kept.
enum PdfEditLoss {
  /// A digital signature. Any change ends it. What it looks like stays on the
  /// page, but it proves nothing any more.
  signature,

  /// Fields to fill in. What is filled in stays on the page, as a part of it.
  formFields,

  /// What is filled in some fields, as the file does not say how to draw it.
  /// It is **not on the page** any more: fill in the original again, and print
  /// it to a file with a program that shows it.
  fieldValues,

  /// A link or a bookmark to a page that is not taken, or that is not there.
  links,

  /// Files inside the file.
  attachments,

  /// Small programs, such as one that adds up the fields of a form.
  scripts,

  /// The structure that tells programs that read aloud what is a heading, a
  /// table or a list.
  structure,

  /// The promise to follow a standard for archives or for print, such as PDF/A.
  archiving,

  /// Numbers of pages that are not plain ones, such as iv or A-3.
  pageLabels,

  /// The author, the subject or the keywords.
  details,
}
