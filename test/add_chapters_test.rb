# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../lib/epub_tools/add_chapters'
require 'nokogiri'

class AddChaptersTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    # Directories for chapters and EPUB OEBPS
    @chapters_dir = File.join(@tmp, 'chapters')
    @epub_dir     = File.join(@tmp, 'OEBPS')
    Dir.mkdir(@chapters_dir)
    Dir.mkdir(@epub_dir)

    # Create sample chapter files
    @chap0 = File.join(@chapters_dir, 'chapter_0.xhtml')
    @chap1 = File.join(@chapters_dir, 'chapter_1.xhtml')
    File.write(@chap0, '<html><body><p>Prologue</p></body></html>')
    File.write(@chap1, '<html><body><p>First</p></body></html>')

    # Create minimal package.opf
    @opf_file = File.join(@epub_dir, 'package.opf')
    opf_content = <<~XML
      <?xml version="1.0"?>
      <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id" xml:lang="en">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        </metadata>
        <manifest>
        </manifest>
        <spine>
        </spine>
      </package>
    XML
    File.write(@opf_file, opf_content)

    # Create minimal nav.xhtml
    @nav_file = File.join(@epub_dir, 'nav.xhtml')
    nav_content = <<~XHTML
      <?xml version="1.0" encoding="utf-8"?>
      <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en">
        <body>
          <nav epub:type="toc" id="toc">
            <ol>
            </ol>
          </nav>
        </body>
      </html>
    XHTML
    File.write(@nav_file, nav_content)
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def test_run_moves_files_and_updates_opf_and_nav
    result = EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    verify_return_value(result)
    verify_files_moved
    verify_opf_structure
    verify_nav_structure
  end

  private

  def verify_return_value(result)
    assert_instance_of Array, result
    assert_equal 2, result.size
    assert_includes result, 'chapter_0.xhtml'
    assert_includes result, 'chapter_1.xhtml'
  end

  def verify_files_moved
    assert_empty Dir.glob(File.join(@chapters_dir, '*.xhtml'))
    assert_path_exists File.join(@epub_dir, 'chapter_0.xhtml')
    assert_path_exists File.join(@epub_dir, 'chapter_1.xhtml')
  end

  def verify_opf_structure
    doc = parse_opf_document
    opf_data = extract_opf_data(doc)

    assert_includes opf_data[:hrefs], 'chapter_0.xhtml'
    assert_includes opf_data[:hrefs], 'chapter_1.xhtml'
    assert_includes opf_data[:ids], 'chap0'
    assert_includes opf_data[:ids], 'chap1'
    assert_includes opf_data[:refs], 'chap0'
    assert_includes opf_data[:refs], 'chap1'
  end

  def verify_nav_structure
    links = extract_nav_links

    assert_equal 2, links.size
    assert_equal 'chapter_0.xhtml', links[0]['href']
    assert_equal 'Prologue', links[0].text
    assert_equal 'chapter_1.xhtml', links[1]['href']
    assert_equal 'Chapter 1', links[1].text
  end

  def parse_opf_document
    Nokogiri::XML(File.read(@opf_file)) { |cfg| cfg.default_xml.noblanks }
  end

  def extract_opf_data(doc)
    items = doc.xpath('//xmlns:manifest/xmlns:item')
    idrefs = doc.xpath('//xmlns:spine/xmlns:itemref')

    {
      hrefs: items.map { |i| i['href'] },
      ids: items.map { |i| i['id'] },
      refs: idrefs.map { |ir| ir['idref'] }
    }
  end

  def extract_nav_links
    nav_doc = Nokogiri::XML(File.read(@nav_file))
    nav_doc.remove_namespaces!
    nav_doc.xpath('//nav/ol/li/a')
  end
end

class AddChaptersHalfChapterTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    @chapters_dir = File.join(@tmp, 'chapters')
    @epub_dir = File.join(@tmp, 'OEBPS')
    Dir.mkdir(@chapters_dir)
    Dir.mkdir(@epub_dir)
    create_chapter_files
    create_opf_and_nav
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def test_half_chapter_sorting_and_labels
    result = EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    assert_equal %w[chapter_1.xhtml chapter_1_5.xhtml chapter_2.xhtml], result
  end

  def test_half_chapter_nav_label
    EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    nav_doc = Nokogiri::XML(File.read(File.join(@epub_dir, 'nav.xhtml')))
    nav_doc.remove_namespaces!
    links = nav_doc.xpath('//nav/ol/li/a')

    assert_equal 'Chapter 1', links[0].text
    assert_equal 'Chapter 1.5', links[1].text
    assert_equal 'Chapter 2', links[2].text
  end

  def test_half_chapter_opf_id
    EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    doc = Nokogiri::XML(File.read(File.join(@epub_dir, 'package.opf')))
    ids = doc.xpath('//xmlns:manifest/xmlns:item').map { |i| i['id'] }

    assert_includes ids, 'chap1_5'
  end

  private

  def create_chapter_files
    File.write(File.join(@chapters_dir, 'chapter_1.xhtml'), '<html><body>Ch1</body></html>')
    File.write(File.join(@chapters_dir, 'chapter_1_5.xhtml'), '<html><body>Ch1.5</body></html>')
    File.write(File.join(@chapters_dir, 'chapter_2.xhtml'), '<html><body>Ch2</body></html>')
  end

  def create_opf_and_nav
    File.write(File.join(@epub_dir, 'package.opf'), <<~XML)
      <?xml version="1.0"?>
      <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id" xml:lang="en">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"></metadata>
        <manifest></manifest>
        <spine></spine>
      </package>
    XML
    File.write(File.join(@epub_dir, 'nav.xhtml'), <<~XHTML)
      <?xml version="1.0" encoding="utf-8"?>
      <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en">
        <body>
          <nav epub:type="toc" id="toc"><ol></ol></nav>
        </body>
      </html>
    XHTML
  end
end

class AddChaptersReadingOrderTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    @chapters_dir = File.join(@tmp, 'chapters')
    @epub_dir = File.join(@tmp, 'OEBPS')
    FileUtils.mkdir_p([@chapters_dir, @epub_dir])
    create_book_with_two_chapters
    write_chapter('chapter_1b.xhtml', '<h1>Chapter 1b: Later</h1>')
    write_chapter('chapter_1a.xhtml', '<h1>Chapter 1a: Side</h1>')
    write_chapter('chapter_3.xhtml', '<p>No heading</p>')
    write_chapter('chapter_epilogue.xhtml', '<h1>Epilogue: After</h1>')
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def test_inserts_chapters_in_reading_order_with_their_headings
    EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    opf = Nokogiri::XML(File.read(File.join(@epub_dir, 'package.opf')))
    nav = Nokogiri::XML(File.read(File.join(@epub_dir, 'nav.xhtml'))).remove_namespaces!
    spine = opf.xpath('//xmlns:itemref').map { |i| i['idref'] }

    assert_equal %w[title chap1 chapter_1a chapter_1b chap2 chap3 chapter_epilogue], spine
    assert_equal ['Title Page', 'Chapter 1', 'Chapter 1a: Side', 'Chapter 1b: Later', 'Chapter 2', 'Chapter 3',
                  'Epilogue: After'],
                 nav.xpath('//nav/ol/li/a').map(&:text)
  end

  def test_continued_chapter_goes_before_side_chapters
    write_chapter('chapter_1_5.xhtml', '<h1>Chapter 1.5</h1>')
    EpubTools::AddChapters.new(chapters_dir: @chapters_dir, oebps_dir: @epub_dir).run

    assert_equal %w[title chap1 chap1_5 chapter_1a chapter_1b chap2 chap3 chapter_epilogue], spine_idrefs
    assert_equal %w[title.xhtml chapter_1.xhtml chapter_1_5.xhtml chapter_1a.xhtml chapter_1b.xhtml chapter_2.xhtml
                    chapter_3.xhtml chapter_epilogue.xhtml], nav_hrefs
  end

  private

  def spine_idrefs
    Nokogiri::XML(File.read(File.join(@epub_dir, 'package.opf'))).xpath('//xmlns:itemref').map { |i| i['idref'] }
  end

  def nav_hrefs
    nav = Nokogiri::XML(File.read(File.join(@epub_dir, 'nav.xhtml'))).remove_namespaces!
    nav.xpath('//nav/ol/li/a').map { |a| a['href'] }
  end

  def write_chapter(name, body)
    File.write(File.join(@chapters_dir, name), "<html xmlns=\"http://www.w3.org/1999/xhtml\"><body>#{body}</body></html>")
  end

  def create_book_with_two_chapters
    File.write(File.join(@epub_dir, 'package.opf'), <<~XML)
      <?xml version="1.0"?>
      <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id" xml:lang="en">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"></metadata>
        <manifest>
          <item id="title" href="title.xhtml" media-type="application/xhtml+xml"/>
          <item id="chap1" href="chapter_1.xhtml" media-type="application/xhtml+xml"/>
          <item id="chap2" href="chapter_2.xhtml" media-type="application/xhtml+xml"/>
        </manifest>
        <spine><itemref idref="title"/><itemref idref="chap1"/><itemref idref="chap2"/></spine>
      </package>
    XML
    File.write(File.join(@epub_dir, 'nav.xhtml'), <<~XHTML)
      <?xml version="1.0" encoding="utf-8"?>
      <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en">
        <body>
          <nav epub:type="toc" id="toc"><ol>
            <li><a href="title.xhtml">Title Page</a></li>
            <li><a href="chapter_1.xhtml">Chapter 1</a></li>
            <li><a href="chapter_2.xhtml">Chapter 2</a></li>
          </ol></nav>
        </body>
      </html>
    XHTML
  end
end
