<?xml version="1.0" encoding="UTF-8"?>
<!--
  This file is part of Featurepack E-Rechnung VT
  Copyright by AM - Consulting GmbH 2025
  License under /AppServer/XML/License-AMC.txt

  CUSTOM:AMC/MEB:30.11.2026:V3.0 - Standard-Mapping Ausgang Schritt 2:
  Zwischenformat V3 (invoice version="3") nach CII (ZUGFeRD EXTENDED / EN16931 / XRechnung).

  Bildet den bisherigen Java-Weg nach (InternToMustangProcessor + Mustang ZUGFeRD2PullProvider
  inkl. Rechenwerk LineCalculator/TransactionCalculator). Gleichheit wird mit
  "PRUEFE_ZWISCHENFORMAT ... MAPPING2 DEFAULT" gegen den Java-Weg nachgewiesen.

  Parameter (Konvertierungsschluessel):
    INTERFACE      Z = EXTENDED, E = EN16931, X = XRechnung (ohne Schluessel: eInvoiceData/interfaceType, sonst Z)
    NOTES          Kommaliste der Kopf-Hinweise (STDTEXT,FUSSTEXT,FREITEXT,IHRTEXT,KOPFTEXT,FACTORINGTEXT,GF), leer = alle
    ITEMNAME       TEXT = Verkaufstext als Positionsname
    ACCOUNTINGREF  Belegtext als Kontierung des Kaeufers (BT-19)
    GLAEUBIGERID   Glaeubiger-ID bei Lastschrift (BT-90)

  Anpassen: Kopie dieser Datei unter AppServer/XML ablegen und im SysConf als Mapping eintragen.
  Rechenfunktionen (f:hu, f:div, f:fmt) nicht aendern - sie bilden die Java-Rundung exakt nach.
-->
<xsl:stylesheet version="3.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:f="urn:amc:erechnung:funktionen"
    xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100"
    xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100"
    xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100"
    xmlns:qdt="urn:un:unece:uncefact:data:standard:QualifiedDataType:100"
    xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
    exclude-result-prefixes="xs f">

  <xsl:output method="xml" encoding="UTF-8" indent="yes"/>

  <xsl:param name="INTERFACE" as="xs:string?" select="()"/>
  <xsl:param name="NOTES" as="xs:string?" select="()"/>
  <xsl:param name="ITEMNAME" as="xs:string?" select="()"/>
  <xsl:param name="ACCOUNTINGREF" as="xs:string?" select="()"/>
  <xsl:param name="GLAEUBIGERID" as="xs:string?" select="()"/>

  <!-- ================================================================== -->
  <!-- Grundfunktionen                                                     -->
  <!-- ================================================================== -->

  <!-- Wert eines Feldes: () = null (fehlt oder nil), sonst der Text -->
  <xsl:function name="f:s" as="xs:string?">
    <xsl:param name="e" as="element()?"/>
    <xsl:sequence select="if (exists($e) and not($e/@nil = 'true')) then string($e) else ()"/>
  </xsl:function>

  <!-- Java String.trim() (XML kennt nur diese Steuerzeichen) -->
  <xsl:function name="f:trim" as="xs:string">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="replace(string($s), '^[\s]+|[\s]+$', '')"/>
  </xsl:function>

  <xsl:function name="f:leer" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="empty($s) or f:trim($s) = ''"/>
  </xsl:function>

  <!-- BigDecimal aus Text (wie new BigDecimal(String)); ungueltig = Abbruch wie in Java -->
  <xsl:function name="f:d" as="xs:decimal?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:choose>
      <xsl:when test="empty($s)"><xsl:sequence select="()"/></xsl:when>
      <xsl:when test="matches($s, '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)$')">
        <xsl:variable name="t" select="replace(replace($s, '^\+', ''), '\.$', '')"/>
        <xsl:sequence select="xs:decimal(if (starts-with($t, '.')) then concat('0', $t) else if (starts-with($t, '-.')) then concat('-0', substring($t, 2)) else $t)"/>
      </xsl:when>
      <xsl:when test="matches($s, '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)[eE][+-]?[0-9]+$')">
        <xsl:variable name="m" select="f:d(replace($s, '[eE].*$', ''))"/>
        <xsl:variable name="e" select="xs:integer(replace(replace($s, '^.*[eE]', ''), '^\+', ''))"/>
        <xsl:sequence select="if ($e ge 0) then $m * f:p10($e) else f:div-exakt($m, f:p10(-$e))"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:message terminate="yes">Keine Zahl: '<xsl:value-of select="$s"/>'</xsl:message>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="f:p10" as="xs:integer">
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="xs:integer(concat('1', string-join(for $i in 1 to $n return '0', '')))"/>
  </xsl:function>

  <!-- Anzahl Nachkommastellen der kanonischen Darstellung -->
  <xsl:function name="f:nks" as="xs:integer">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:sequence select="string-length(substring-after(string($x), '.'))"/>
  </xsl:function>

  <!-- ganze Zahl i / 10^n als exakter Dezimalwert -->
  <xsl:function name="f:verschiebe" as="xs:decimal">
    <xsl:param name="i" as="xs:integer"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="z" select="string(abs($i))"/>
    <xsl:variable name="p" select="concat(string-join(for $k in string-length($z) to $n return '0', ''), $z)"/>
    <xsl:variable name="v" select="if ($n = 0) then $z else concat(substring($p, 1, string-length($p) - $n), '.', substring($p, string-length($p) - $n + 1))"/>
    <xsl:sequence select="xs:decimal(concat(if ($i lt 0) then '-' else '', $v))"/>
  </xsl:function>

  <!-- Division ohne Rundung, nur fuer Zehnerpotenzen (Exponent-Schreibweise) -->
  <xsl:function name="f:div-exakt" as="xs:decimal">
    <xsl:param name="a" as="xs:decimal"/>
    <xsl:param name="p" as="xs:integer"/>
    <xsl:variable name="n" select="string-length(string($p)) - 1"/>
    <xsl:variable name="k" select="f:nks($a)"/>
    <xsl:sequence select="f:verschiebe(xs:integer($a * f:p10($k)), $k + $n)"/>
  </xsl:function>

  <!-- BigDecimal.setScale(n, HALF_UP) -->
  <xsl:function name="f:hu" as="xs:decimal">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="k" select="max((f:nks($x), $n))"/>
    <xsl:variable name="i" select="xs:integer(abs($x) * f:p10($k))"/>
    <xsl:variable name="teiler" select="f:p10($k - $n)"/>
    <xsl:variable name="q" select="$i idiv $teiler"/>
    <xsl:variable name="r" select="$i mod $teiler"/>
    <xsl:variable name="q2" select="if (2 * $r ge $teiler and $teiler gt 1) then $q + 1 else $q"/>
    <xsl:sequence select="f:verschiebe(if ($x lt 0) then -$q2 else $q2, $n)"/>
  </xsl:function>

  <!-- a.divide(b, n, HALF_UP) -->
  <xsl:function name="f:div" as="xs:decimal">
    <xsl:param name="a" as="xs:decimal"/>
    <xsl:param name="b" as="xs:decimal"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:if test="$b = 0">
      <xsl:message terminate="yes">Division durch 0</xsl:message>
    </xsl:if>
    <xsl:variable name="k" select="max((f:nks($a), f:nks($b)))"/>
    <xsl:variable name="ai" select="xs:integer(abs($a) * f:p10($k))"/>
    <xsl:variable name="bi" select="xs:integer(abs($b) * f:p10($k))"/>
    <xsl:variable name="z" select="$ai * f:p10($n)"/>
    <xsl:variable name="q" select="$z idiv $bi"/>
    <xsl:variable name="r" select="$z mod $bi"/>
    <xsl:variable name="q2" select="if (2 * $r ge $bi) then $q + 1 else $q"/>
    <xsl:sequence select="f:verschiebe(if (($a lt 0) != ($b lt 0)) then -$q2 else $q2, $n)"/>
  </xsl:function>

  <!-- setScale(n, HALF_UP).toPlainString() -->
  <xsl:function name="f:fmt" as="xs:string">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="f:plain(f:hu($x, $n), $n)"/>
  </xsl:function>

  <!-- Dezimalwert mit genau n Nachkommastellen ausgeben (Wert hat hoechstens n) -->
  <xsl:function name="f:plain" as="xs:string">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="s" select="string(abs($x))"/>
    <xsl:variable name="g" select="if (contains($s, '.')) then substring-before($s, '.') else $s"/>
    <xsl:variable name="b" select="substring-after($s, '.')"/>
    <xsl:variable name="b2" select="concat($b, string-join(for $i in string-length($b) + 1 to $n return '0', ''))"/>
    <xsl:sequence select="concat(if ($x lt 0) then '-' else '', $g, if ($n gt 0) then concat('.', $b2) else '')"/>
  </xsl:function>



  <xsl:function name="f:wahr" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="$s = 'true'"/>
  </xsl:function>

  <!-- APplus-Flag "1"/"true" -->
  <xsl:function name="f:flag" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="exists($s) and (f:trim($s) = '1' or lower-case(f:trim($s)) = 'true')"/>
  </xsl:function>

  <!-- nDigitFormatDecimalRange(v, 18, 4): von 18 Stellen abwaerts kuerzen, solange sich der gerundete Wert nicht aendert -->
  <xsl:function name="f:stellen" as="xs:integer">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:param name="k" as="xs:integer"/>
    <xsl:sequence select="if ($k gt 4 and f:hu($x, $k) = f:hu($x, $k - 1)) then f:stellen($x, $k - 1) else $k"/>
  </xsl:function>

  <xsl:function name="f:preis" as="xs:string">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:variable name="k" select="if (f:nks($x) le 18) then max((4, f:nks($x))) else f:stellen($x, 18)"/>
    <xsl:sequence select="f:fmt($x, $k)"/>
  </xsl:function>

  <xsl:function name="f:betrag" as="xs:string">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:sequence select="f:fmt($x, 2)"/>
  </xsl:function>

  <!-- Ist der Text eine Zahl im Sinne von new BigDecimal(String)? -->
  <xsl:function name="f:istZahl" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="exists($s) and matches($s, '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$')"/>
  </xsl:function>

  <!-- new BigDecimal(s).toString() (mit Exponentenschreibweise wie in Java) -->
  <xsl:function name="f:bdString" as="xs:string">
    <xsl:param name="s" as="xs:string"/>
    <xsl:if test="not(f:istZahl($s))">
      <xsl:message terminate="yes">Keine Zahl: '<xsl:value-of select="$s"/>'</xsl:message>
    </xsl:if>
    <xsl:variable name="mant" select="replace(replace($s, '[eE].*$', ''), '^[+-]', '')"/>
    <xsl:variable name="neg" select="starts-with($s, '-')"/>
    <xsl:variable name="exp" select="if (matches($s, '[eE]')) then xs:integer(replace(replace($s, '^.*[eE]', ''), '^\+', '')) else 0"/>
    <xsl:variable name="frac" select="substring-after($mant, '.')"/>
    <xsl:variable name="ziffern" select="replace(concat(substring-before(concat($mant, '.'), '.'), $frac), '^0+(.)', '$1')"/>
    <xsl:variable name="koeff" select="if ($ziffern = '') then '0' else $ziffern"/>
    <xsl:variable name="scale" select="string-length($frac) - $exp"/>
    <xsl:variable name="adj" select="-$scale + string-length($koeff) - 1"/>
    <xsl:variable name="vz" select="if ($neg and $koeff != '0') then '-' else ''"/>
    <xsl:sequence select="
        if ($scale = 0) then concat($vz, $koeff)
        else if ($scale gt 0 and $adj ge -6) then
          concat($vz,
            if (string-length($koeff) gt $scale)
            then concat(substring($koeff, 1, string-length($koeff) - $scale), '.', substring($koeff, string-length($koeff) - $scale + 1))
            else concat('0.', string-join(for $i in 1 to $scale - string-length($koeff) return '0', ''), $koeff))
        else concat($vz, substring($koeff, 1, 1),
            if (string-length($koeff) gt 1) then concat('.', substring($koeff, 2)) else '',
            'E', if ($adj ge 0) then '+' else '', $adj)"/>
  </xsl:function>

  <!-- ================================================================== -->
  <!-- Datum (SimpleDateFormat lenient nachgebildet)                       -->
  <!-- ================================================================== -->

  <!-- Kalender lenient: Monat/Tag duerfen ueberlaufen -->
  <xsl:function name="f:tag" as="xs:date">
    <xsl:param name="j" as="xs:integer"/>
    <xsl:param name="m" as="xs:integer"/>
    <xsl:param name="t" as="xs:integer"/>
    <xsl:variable name="basis" select="xs:date(concat(format-integer($j, '0000'), '-01-01'))"/>
    <xsl:variable name="mon" select="$basis + xs:yearMonthDuration(concat(if ($m - 1 lt 0) then '-' else '', 'P', abs($m - 1), 'M'))"/>
    <xsl:sequence select="$mon + xs:dayTimeDuration(concat(if ($t - 1 lt 0) then '-' else '', 'P', abs($t - 1), 'D'))"/>
  </xsl:function>

  <xsl:function name="f:gruppen" as="xs:integer*">
    <xsl:param name="s" as="xs:string"/>
    <xsl:param name="re" as="xs:string"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="for $i in 1 to $n return xs:integer(replace($s, concat($re, '.*$'), concat('$', $i), 's'))"/>
  </xsl:function>

  <!-- new SimpleDateFormat("yyyy-MM-dd").parse(s), Fehler = () -->
  <xsl:function name="f:datumJMT" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:variable name="re" select="'^([0-9]+)-([0-9]+)-([0-9]+)'"/>
    <xsl:choose>
      <xsl:when test="exists($s) and matches($s, $re, 's')">
        <xsl:variable name="g" select="f:gruppen($s, $re, 3)"/>
        <xsl:sequence select="f:tag($g[1], $g[2], $g[3])"/>
      </xsl:when>
      <xsl:otherwise><xsl:sequence select="()"/></xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- parseDate(NETTODATUM): "yyyy-MM-dd'T'HH:mm:ss.SSS", sonst "dd.MM.yyyy HH:mm:ss" -->
  <xsl:function name="f:datumZeit" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:variable name="re1" select="'^([0-9]+)-([0-9]+)-([0-9]+)T([0-9]+):([0-9]+):([0-9]+)\.([0-9]+)'"/>
    <xsl:variable name="re2" select="'^([0-9]+)\.([0-9]+)\.([0-9]+) ([0-9]+):([0-9]+):([0-9]+)'"/>
    <xsl:choose>
      <xsl:when test="empty($s) or $s = ''"><xsl:sequence select="()"/></xsl:when>
      <xsl:when test="matches($s, $re1, 's')">
        <xsl:variable name="g" select="f:gruppen($s, $re1, 7)"/>
        <xsl:sequence select="f:mitZeit(f:tag($g[1], $g[2], $g[3]), $g[4], $g[5], $g[6], $g[7])"/>
      </xsl:when>
      <xsl:when test="matches($s, $re2, 's')">
        <xsl:variable name="g" select="f:gruppen($s, $re2, 6)"/>
        <xsl:sequence select="f:mitZeit(f:tag($g[3], $g[2], $g[1]), $g[4], $g[5], $g[6], 0)"/>
      </xsl:when>
      <xsl:otherwise><xsl:sequence select="()"/></xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="f:mitZeit" as="xs:date">
    <xsl:param name="d" as="xs:date"/>
    <xsl:param name="h" as="xs:integer"/>
    <xsl:param name="mi" as="xs:integer"/>
    <xsl:param name="se" as="xs:integer"/>
    <xsl:param name="ms" as="xs:integer"/>
    <xsl:variable name="msGesamt" select="(($h * 60 + $mi) * 60 + $se) * 1000 + $ms"/>
    <xsl:sequence select="$d + xs:dayTimeDuration(concat('P', $msGesamt idiv 86400000, 'D'))"/>
  </xsl:function>

  <xsl:function name="f:d102" as="xs:string">
    <xsl:param name="d" as="xs:date"/>
    <xsl:sequence select="format-date($d, '[Y0001][M01][D01]')"/>
  </xsl:function>

  <xsl:function name="f:isoDatum" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="if (exists($s) and $s castable as xs:date) then xs:date($s) else ()"/>
  </xsl:function>

  <!-- ================================================================== -->
  <!-- Profil und Einstellungen                                            -->
  <!-- ================================================================== -->

  <xsl:variable name="inv" select="/invoice"/>
  <xsl:variable name="schnittstelle" as="xs:string">
    <xsl:variable name="roh" select="if (exists($INTERFACE)) then $INTERFACE else f:s($inv/eInvoiceData[not(@nil = 'true')]/interfaceType)"/>
    <xsl:sequence select="if (exists($roh) and f:trim($roh) != '') then f:trim($roh) else 'Z'"/>
  </xsl:variable>
  <xsl:variable name="profil" as="xs:string">
    <xsl:choose>
      <xsl:when test="$schnittstelle = 'Z'">EXTENDED</xsl:when>
      <xsl:when test="$schnittstelle = 'X'">XRECHNUNG</xsl:when>
      <xsl:when test="$schnittstelle = 'E'">EN16931</xsl:when>
      <xsl:otherwise>
        <xsl:message terminate="yes">ERechnung-Schnittstelle nicht bekannt: <xsl:value-of select="$schnittstelle"/>!</xsl:message>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:variable>
  <xsl:variable name="ext" select="$profil = 'EXTENDED'"/>
  <xsl:variable name="nurEineZB" select="$schnittstelle = ('X', 'E')"/>

  <xsl:variable name="meta" select="$inv/metadata[not(@nil = 'true')]"/>
  <xsl:variable name="sprache" select="f:s($meta/language)"/>
  <xsl:variable name="de" select="empty($sprache) or $sprache = '' or lower-case($sprache) = 'de'"/>
  <xsl:variable name="verkaeufer" select="$inv/sellerAddress[not(@nil = 'true')]"/>
  <xsl:variable name="rechnungsadresse" select="$inv/invoiceAddress[not(@nil = 'true')]"/>
  <xsl:variable name="waehrung" select="f:s($meta/currency)"/>

  <xsl:function name="f:hinweisAn" as="xs:boolean">
    <xsl:param name="feld" as="xs:string"/>
    <xsl:sequence select="empty($NOTES) or f:trim($NOTES) = '' or (some $t in tokenize($NOTES, ',') satisfies upper-case(f:trim($t)) = upper-case($feld))"/>
  </xsl:function>

  <xsl:function name="f:eintrag" as="xs:string?">
    <xsl:param name="map" as="element()?"/>
    <xsl:param name="key" as="xs:string"/>
    <xsl:sequence select="f:s($map/entry[@key = $key][1])"/>
  </xsl:function>

  <!-- Zahlart Lastschrift: fuehrende Ziffern 1, 5, 32, 33 -->
  <xsl:variable name="lastschrift" as="xs:boolean">
    <xsl:variable name="za" select="f:s($rechnungsadresse/paymentMethods)"/>
    <xsl:variable name="code" select="if (exists($za) and matches(f:trim($za), '^\p{Nd}')) then replace(f:trim($za), '^(\p{Nd}+).*$', '$1', 's') else ''"/>
    <xsl:sequence select="exists($verkaeufer) and exists($rechnungsadresse) and $code = ('1', '5', '32', '33')"/>
  </xsl:variable>

  <!-- ================================================================== -->
  <!-- Positionen                                                          -->
  <!-- ================================================================== -->

  <xsl:variable name="positionen" select="$inv/items[not(@nil = 'true')]/item"/>
  <xsl:variable name="belegArt" select="f:s($meta/invoiceTypePa)"/>

  <xsl:function name="f:nettoAnz" as="xs:decimal?">
    <xsl:param name="p" as="element()"/>
    <xsl:variable name="a" select="$p/amounts[not(@nil = 'true')]"/>
    <xsl:variable name="ne" select="f:d(f:s($a/netRevenue))"/>
    <xsl:variable name="er" select="f:d(f:s($a/revenue))"/>
    <xsl:variable name="ne2" select="f:d(f:s($a/net))"/>
    <xsl:sequence select="if (empty($a)) then ()
        else if (exists($ne) and $ne != 0) then $ne
        else if (exists($er) and $er != 0) then $er
        else if (exists($ne2)) then $ne2 * (if (exists(f:s($p/quantity))) then f:d(f:s($p/quantity)) else 1)
        else ()"/>
  </xsl:function>

  <!-- isAdvanceDeduction: verrechnete Anzahlung/Abschlag -->
  <xsl:function name="f:istAnzahlung" as="xs:boolean">
    <xsl:param name="p" as="element()"/>
    <xsl:variable name="ref" select="$p/references[not(@nil = 'true')]"/>
    <xsl:variable name="ur" select="f:s($ref/originalInvoice)"/>
    <xsl:choose>
      <xsl:when test="f:wahr(f:s($p/dontPrint)) or empty($ref) or f:leer($ur)"><xsl:sequence select="false()"/></xsl:when>
      <xsl:when test="exists($meta) and f:trim($ur) = f:s($meta/invoiceNumber)"><xsl:sequence select="false()"/></xsl:when>
      <xsl:when test="exists($meta) and exists($belegArt) and upper-case(f:trim($belegArt)) = ('GU', 'SG', 'TSG', 'AG', 'BG')"><xsl:sequence select="false()"/></xsl:when>
      <xsl:otherwise>
        <xsl:variable name="betrag" select="f:nettoAnz($p)"/>
        <xsl:sequence select="
            if (empty($betrag) or $betrag ge 0) then false()
            else if (f:wahr(f:s($ref/originalInvoiceTypePaKnown)))
              then (exists(f:s($ref/originalInvoiceTypePa)) and upper-case(f:trim(f:s($ref/originalInvoiceTypePa))) = ('AN', 'AB', 'AV'))
            else (exists(f:s($ref/positionType)) and upper-case(f:trim(f:s($ref/positionType))) = 'A')"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- Koepfe mit "Preis aus Unterpositionen" (findPricedHeads) -->
  <xsl:variable name="kopfKandidaten" as="element()*">
    <xsl:for-each select="$positionen">
      <xsl:variable name="hp" select="f:s(userPos)"/>
      <xsl:variable name="a" select="amounts[not(@nil = 'true')]"/>
      <xsl:if test="not(f:leer($hp)) and exists($a) and empty(f:s($a/net)) and exists(f:s($a/revenue))
                    and f:d(f:s($a/revenue)) != 0 and not(f:wahr(f:s(dontPrint)))
                    and not(f:flag(f:s(specialFlags[not(@nil = 'true')]/subtotal)))">
        <xsl:variable name="eigen" select="f:d(f:s($a/tax[not(@nil = 'true')]/taxRate))"/>
        <xsl:variable name="praefix" select="concat(f:trim($hp), '.')"/>
        <xsl:variable name="kinder" select="for $c in $positionen
            return if (exists(f:s($c/userPos)) and starts-with(f:trim(f:s($c/userPos)), $praefix)
                       and exists($c/amounts[not(@nil = 'true')]/tax[not(@nil = 'true')]/taxRate[not(@nil = 'true')]))
                   then f:d(f:s($c/amounts/tax/taxRate)) else ()"/>
        <xsl:variable name="satz" select="if (exists($eigen)) then $eigen
            else if (empty($kinder)) then ()
            else if (every $k in $kinder satisfies $k = $kinder[1]) then $kinder[1] else ()"/>
        <xsl:if test="exists($satz)">
          <k idx="{position()}" pos="{f:trim($hp)}" satz="{$satz}"/>
        </xsl:if>
      </xsl:if>
    </xsl:for-each>
  </xsl:variable>
  <xsl:variable name="koepfe" as="element()*">
    <xsl:for-each select="$kopfKandidaten">
      <xsl:variable name="c" select="."/>
      <xsl:if test="not(some $o in $kopfKandidaten satisfies ($o/@idx != $c/@idx and starts-with($c/@pos, concat($o/@pos, '.'))))">
        <xsl:sequence select="$c"/>
      </xsl:if>
    </xsl:for-each>
  </xsl:variable>

  <xsl:variable name="einheiten" select="map{
      'me':'C62', '100_Stk':'C62', '1000_Stk':'C62', 'St':'C62', 'Stück':'C62',
      'bar':'BAR', 'cm2':'CMK', 'g':'GRM', 'h':'HUR', 'Karton':'XCT', 'kg':'KGM', 'kPa':'KPA',
      'l':'LTR', 'm':'MTR', 'm2':'MTK', 'mbar':'MBR', 'mi':'SMI', 'mm':'MMT', 'mmWS':'MMWS',
      'Pa':'PAL', 't':'TNE'}"/>

  <!-- Ausgegebene Positionen mit allen Rechenwerten (extractInvoiceItems + LineCalculator) -->
  <xsl:variable name="zeilen" as="element()*">
    <xsl:for-each select="$positionen">
      <xsl:variable name="idx" select="position()"/>
      <xsl:if test="@nil = 'true'">
        <xsl:message terminate="yes">Position ist leer (nil)</xsl:message>
      </xsl:if>
      <xsl:if test="not(f:wahr(f:s(dontPrint))) and not(f:istAnzahlung(.))">
        <xsl:sequence select="f:zeile(., $idx)"/>
      </xsl:if>
    </xsl:for-each>
  </xsl:variable>

  <xsl:function name="f:zeile" as="element()">
    <xsl:param name="p" as="element()"/>
    <xsl:param name="idx" as="xs:integer"/>
    <xsl:variable name="a" select="$p/amounts[not(@nil = 'true')]"/>
    <xsl:variable name="steuer" select="$a/tax[not(@nil = 'true')]"/>
    <xsl:variable name="menge0" select="if (exists(f:s($p/quantity))) then f:d(f:s($p/quantity)) else 1.0"/>
    <xsl:variable name="kopf" select="$koepfe[xs:integer(@idx) = $idx]"/>
    <xsl:variable name="up" select="f:s($p/userPos)"/>
    <xsl:variable name="imKopf" select="empty($kopf) and exists($up) and exists($koepfe)
        and (some $k in $koepfe satisfies (xs:integer($k/@idx) != $idx and starts-with(f:trim($up), concat($k/@pos, '.'))))"/>
    <xsl:variable name="pq" select="f:d(f:s($a/packageQuantity))"/>
    <xsl:variable name="packmenge" select="if (exists($pq) and $pq != 0) then $pq else 1.0"/>
    <xsl:variable name="net" select="f:d(f:s($a/net))"/>
    <xsl:variable name="mipm" select="f:d(f:s($a/mengeInPreisMe))"/>
    <xsl:variable name="ne" select="f:d(f:s($a/netRevenue))"/>
    <xsl:variable name="fall1" select="exists($mipm) and $mipm != 0 and $menge0 != 0 and exists($net) and $net != 0 and exists($ne) and $ne != 0"/>
    <xsl:variable name="fall2" select="not($fall1) and exists($mipm) and $mipm != 0 and $menge0 != 0 and exists($net)"/>
    <xsl:variable name="preis0" as="xs:decimal" select="
        if (exists($kopf)) then (if ($menge0 != 0) then f:div(f:d(f:s($a/revenue)), $menge0, 10) else f:d(f:s($a/revenue)))
        else if ($fall1) then f:div($ne, $menge0, 10)
        else if ($fall2) then f:div($net * $mipm, $menge0 * $packmenge, 10)
        else if (exists($net)) then $net else 0"/>
    <xsl:variable name="basis" as="xs:decimal" select="if (exists($kopf) or $fall1 or $fall2) then 1 else $packmenge"/>
    <xsl:variable name="satz" as="xs:decimal" select="
        if (exists($kopf)) then xs:decimal($kopf/@satz)
        else if (exists($steuer) and exists(f:s($steuer/taxRate))) then f:d(f:s($steuer/taxRate)) else 0"/>
    <xsl:variable name="rabatte" select="for $f in ('discountAmount', 'discountAmount2', 'quantityDiscountAmount')
        return (f:d(f:s($a/*[local-name() = $f])), 0)[1]"/>
    <xsl:variable name="summRabatt" select="sum(($rabatte[. gt 0], 0.0))"/>
    <xsl:variable name="summZuschlag" select="-sum(($rabatte[. lt 0], 0.0))"/>
    <xsl:variable name="ohnePreis" select="f:wahr(f:s($p/dontPrintPrice)) or $imKopf"/>
    <xsl:variable name="negativ" select="$schnittstelle = 'E' and not($ohnePreis) and $preis0 lt 0 and $menge0 != 0"/>
    <xsl:variable name="menge" select="if ($negativ) then -$menge0 else $menge0"/>
    <xsl:variable name="preis1" select="if ($negativ) then -$preis0 else $preis0"/>
    <xsl:variable name="mitRabatt" select="not($ohnePreis) and empty($kopf) and $menge != 0"/>
    <xsl:variable name="zeilenRabatt" select="if ($mitRabatt and $summRabatt gt 0 and $negativ) then $summRabatt else ()"/>
    <xsl:variable name="stueckRabatt" select="if ($mitRabatt and $summRabatt gt 0 and not($negativ)) then f:div($summRabatt * $basis, $menge, 10) else ()"/>
    <xsl:variable name="zuschlag" select="if ($mitRabatt and $summZuschlag gt 0) then $summZuschlag else ()"/>
    <xsl:variable name="preis" select="if ($ohnePreis) then 0.0 else $preis1"/>
    <xsl:variable name="basisMenge" select="if ($ohnePreis) then 1.0 else $basis"/>

    <!-- Steuerkategorie (applyTaxCategory) -->
    <xsl:variable name="kat0" select="f:s($steuer/taxCategory)"/>
    <xsl:variable name="steuertext" select="f:s($steuer/taxText)"/>
    <xsl:variable name="code" select="if (exists($kat0)) then upper-case(f:trim($kat0)) else ''"/>
    <xsl:variable name="standardKat" select="if ($satz = 0) then 'Z' else 'S'"/>
    <xsl:variable name="kat" select="if ($satz != 0) then 'S' else if ($code = ('Z', 'E', 'AE', 'K', 'G')) then $code else $standardKat"/>
    <xsl:variable name="grundStandard" select="
        if ($satz != 0) then ()
        else if ($code = 'E') then (if ($de) then 'Steuerfreier Umsatz' else 'Exempt from VAT')
        else if ($code = 'AE') then (if ($de) then 'Steuerschuldnerschaft des Leistungsempfängers' else 'Reverse charge')
        else if ($code = 'K') then (if ($de) then 'Steuerfreie innergemeinschaftliche Lieferung' else 'Intra-community supply')
        else if ($code = 'G') then (if ($de) then 'Steuerfreie Ausfuhrlieferung' else 'Export outside the EU')
        else ()"/>
    <xsl:variable name="grund" select="if (exists($grundStandard)) then (if (not(f:leer($steuertext))) then f:trim($steuertext) else $grundStandard) else ()"/>
    <xsl:variable name="grundCode" select="
        if ($satz != 0) then () else if ($code = 'AE') then 'VATEX-EU-AE' else if ($code = 'K') then 'VATEX-EU-IC'
        else if ($code = 'G') then 'VATEX-EU-G' else ()"/>

    <!-- LineCalculator -->
    <xsl:variable name="basisQ" select="if ($basisMenge = 0) then 1.0 else $basisMenge"/>
    <xsl:variable name="nettoPreis" select="$preis - ($stueckRabatt, 0)[1]"/>
    <xsl:variable name="abzug" select="($zeilenRabatt, 0)[1] - ($zuschlag, 0)[1]"/>
    <xsl:variable name="zeilenNetto" select="f:hu(f:div($menge * $nettoPreis, $basisQ, 18) - f:hu($abzug, 2), 2)"/>

    <!-- Bezeichnung -->
    <xsl:variable name="txt" select="$p/text[not(@nil = 'true')]"/>
    <xsl:variable name="alsText" select="exists($ITEMNAME) and upper-case(f:trim($ITEMNAME)) = 'TEXT'"/>
    <xsl:variable name="name0" select="
        if (empty($txt)) then ()
        else if ($alsText) then (if (not(f:leer(f:s($txt/text)))) then f:trim(f:s($txt/text)) else f:s($txt/name))
        else f:s($txt/name)"/>
    <xsl:variable name="beschreibung" select="if (exists($txt) and not($alsText)) then f:s($txt/text) else ()"/>
    <xsl:variable name="fl" select="$p/specialFlags[not(@nil = 'true')]"/>
    <xsl:variable name="md" select="$p/masterData[not(@nil = 'true')]"/>
    <xsl:variable name="artnr" select="f:s($md/articleNumber)"/>
    <xsl:variable name="name" select="
        if (not(f:leer($name0))) then f:trim($name0)
        else if (f:flag(f:s($fl/chapterSum))) then 'Kapitelsumme'
        else if (f:flag(f:s($fl/subtotal))) then 'Zwischensumme'
        else if (f:wahr(f:s($p/dontPrintPrice)) or f:flag(f:s($fl/textPosition))) then 'Textposition'
        else if (not(f:leer($artnr))) then f:trim($artnr)
        else $name0"/>

    <xsl:variable name="einheit" select="f:s($p/unit)"/>
    <xsl:variable name="ref" select="$p/references[not(@nil = 'true')]"/>
    <xsl:if test="empty($ref)">
      <xsl:message terminate="yes">Position ohne references</xsl:message>
    </xsl:if>
    <z idx="{$idx}" menge="{$menge}" preis="{$preis}" basis="{$basisMenge}" netto="{$zeilenNetto}"
       steuer="{f:div-exakt($zeilenNetto * $satz, 100)}" satz="{$satz}" kat="{$kat}"
       einheit="{if (exists($einheit)) then ($einheiten($einheit), 'C62')[1] else 'C62'}">
      <xsl:attribute name="lineId" select="(f:s($p/userPos), f:s($p/position), string(count($p/preceding-sibling::item[not(f:wahr(f:s(dontPrint))) and not(f:istAnzahlung(.))]) + 1))[1]"/>
      <xsl:if test="exists($stueckRabatt)"><xsl:attribute name="stueckRabatt" select="$stueckRabatt"/></xsl:if>
      <xsl:if test="exists($zeilenRabatt)"><xsl:attribute name="zeilenRabatt" select="$zeilenRabatt"/></xsl:if>
      <xsl:if test="exists($zuschlag)"><xsl:attribute name="zuschlag" select="$zuschlag"/></xsl:if>
      <xsl:if test="exists($grund)"><xsl:attribute name="grund" select="$grund"/></xsl:if>
      <xsl:if test="exists($grundCode)"><xsl:attribute name="grundCode" select="$grundCode"/></xsl:if>
      <xsl:if test="not(f:leer($steuertext))"><xsl:attribute name="steuertext" select="f:trim($steuertext)"/></xsl:if>
      <xsl:if test="exists($name)"><xsl:attribute name="name" select="$name"/></xsl:if>
      <xsl:if test="exists($beschreibung)"><xsl:attribute name="beschreibung" select="$beschreibung"/></xsl:if>
      <xsl:if test="exists($md)">
        <xsl:if test="exists(f:s($md/articleNumber))"><xsl:attribute name="artnr" select="f:s($md/articleNumber)"/></xsl:if>
        <xsl:if test="exists(f:s($md/customerArticleNumber))"><xsl:attribute name="kdartnr" select="f:s($md/customerArticleNumber)"/></xsl:if>
        <xsl:if test="exists(f:s($md/customsTariffNumber))"><xsl:attribute name="zoll" select="f:s($md/customsTariffNumber)"/></xsl:if>
        <xsl:if test="exists(f:s($md/countryOfOrigin))"><xsl:attribute name="herkunft" select="f:s($md/countryOfOrigin)"/></xsl:if>
      </xsl:if>
      <xsl:if test="exists(f:s($ref/orderPosition))"><xsl:attribute name="bestellpos" select="f:s($ref/orderPosition)"/></xsl:if>
    </z>
  </xsl:function>

  <!-- ================================================================== -->
  <!-- Summen (TransactionCalculator)                                      -->
  <!-- ================================================================== -->

  <xsl:variable name="summeZeilen" as="xs:decimal" select="sum(($zeilen/xs:decimal(@netto), 0.0))"/>
  <xsl:variable name="steuerBasis" as="xs:decimal" select="f:hu($summeZeilen, 2)"/>
  <xsl:variable name="gesamt" as="xs:decimal">
    <xsl:variable name="je" as="xs:decimal*">
      <xsl:for-each-group select="$zeilen" group-by="string(xs:decimal(@satz))">
        <xsl:sequence select="f:hu(sum(current-group()/xs:decimal(@steuer)), 2)"/>
      </xsl:for-each-group>
    </xsl:variable>
    <xsl:sequence select="sum(($je, 0.0)) + $steuerBasis"/>
  </xsl:variable>

  <!-- verrechnete Anzahlungen (addAdvancePayments) -->
  <xsl:variable name="anzahlungen" as="element()*">
    <xsl:for-each select="$positionen[f:istAnzahlung(.)]">
      <xsl:variable name="ref" select="references"/>
      <xsl:variable name="steuer" select="amounts/tax[not(@nil = 'true')]"/>
      <xsl:variable name="netto" select="-f:nettoAnz(.)"/>
      <xsl:variable name="satz" select="if (exists(f:s($steuer/taxRate))) then f:d(f:s($steuer/taxRate)) else 0.0"/>
      <xsl:variable name="st" select="if (exists(f:s($steuer/taxAmount))) then -f:d(f:s($steuer/taxAmount)) else f:div($netto * $satz, 100, 2)"/>
      <xsl:variable name="kat" select="if (not(f:leer(f:s($steuer/taxCategory)))) then upper-case(f:trim(f:s($steuer/taxCategory))) else if ($satz gt 0) then 'S' else 'Z'"/>
      <a rechnung="{f:trim(f:s($ref/originalInvoice))}" satz="{$satz}" kat="{$kat}" brutto="{$netto + $st}" steuer="{$st}">
        <xsl:if test="exists(f:isoDatum(f:s($ref/originalInvoiceDate)))">
          <xsl:attribute name="datum" select="f:d102(f:isoDatum(f:s($ref/originalInvoiceDate)))"/>
        </xsl:if>
      </a>
    </xsl:for-each>
  </xsl:variable>
  <xsl:variable name="vorauszahlung" as="xs:decimal?" select="if (exists($anzahlungen)) then sum($anzahlungen/xs:decimal(@brutto)) else ()"/>
  <xsl:variable name="vorauszahlung2" as="xs:decimal" select="if (exists($vorauszahlung)) then f:hu($vorauszahlung, 2) else 0.0"/>

  <!-- Rundungsausgleich (applyAdvanceRounding) -->
  <xsl:variable name="rundung" as="xs:decimal?">
    <xsl:variable name="brutto" select="f:d(f:s($inv/amounts[not(@nil = 'true')]/grossAmount))"/>
    <xsl:choose>
      <xsl:when test="empty($vorauszahlung) or $vorauszahlung = 0 or empty($brutto) or empty($inv/items[not(@nil = 'true')])">
        <xsl:sequence select="()"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="diff" select="f:hu($brutto, 2) - ($gesamt - $vorauszahlung2)"/>
        <xsl:sequence select="if ($diff != 0 and abs($diff) le 0.01 * (count($anzahlungen) + 1)) then $diff else ()"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:variable>

  <!-- ================================================================== -->
  <!-- Ausgabe                                                             -->
  <!-- ================================================================== -->

  <xsl:template match="/">
    <xsl:variable name="ergebnis">
      <xsl:call-template name="rechnung"/>
    </xsl:variable>
    <xsl:apply-templates select="$ergebnis" mode="cr"/>
  </xsl:template>

  <!-- Zeilenende wie nach dem Parsen des Java-XML: CR LF / CR werden LF -->
  <xsl:template match="node() | @*" mode="cr">
    <xsl:copy><xsl:apply-templates select="node() | @*" mode="cr"/></xsl:copy>
  </xsl:template>
  <xsl:template match="text()" mode="cr" priority="1">
    <xsl:value-of select="replace(., '&#13;&#10;?', '&#10;')"/>
  </xsl:template>
  <xsl:template match="@*" mode="cr" priority="2">
    <xsl:attribute name="{name()}" namespace="{namespace-uri()}" select="replace(., '[&#13;&#10;&#9;]', ' ')"/>
  </xsl:template>

  <xsl:template name="rechnung">
    <xsl:if test="empty($meta)">
      <xsl:message terminate="yes">Rechnung ohne metadata</xsl:message>
    </xsl:if>
    <xsl:if test="empty($meta/additionalData[not(@nil = 'true')])">
      <xsl:message terminate="yes">metadata ohne additionalData</xsl:message>
    </xsl:if>
    <xsl:if test="empty($verkaeufer) or empty($rechnungsadresse)">
      <xsl:message terminate="yes">Verkaeufer oder Rechnungsadresse fehlt</xsl:message>
    </xsl:if>
    <xsl:if test="exists($inv/paymentTerms[not(@nil = 'true')]) and empty($inv/paymentTerms/additionalData[not(@nil = 'true')])">
      <xsl:message terminate="yes">paymentTerms ohne additionalData</xsl:message>
    </xsl:if>
    <xsl:if test="exists($waehrung) and matches($waehrung, '[&amp;&lt;&quot;]')">
      <xsl:message terminate="yes">Waehrung ist kein gueltiger Code: <xsl:value-of select="$waehrung"/></xsl:message>
    </xsl:if>
    <xsl:variable name="ad" select="$meta/additionalData"/>

    <rsm:CrossIndustryInvoice>
      <rsm:ExchangedDocumentContext>
        <xsl:if test="$profil = 'XRECHNUNG'">
          <ram:BusinessProcessSpecifiedDocumentContextParameter>
            <ram:ID>urn:fdc:peppol.eu:2017:poacc:billing:01:1.0</ram:ID>
          </ram:BusinessProcessSpecifiedDocumentContextParameter>
        </xsl:if>
        <ram:GuidelineSpecifiedDocumentContextParameter>
          <ram:ID>
            <xsl:value-of select="if ($profil = 'EXTENDED') then 'urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended'
                else if ($profil = 'XRECHNUNG') then 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0'
                else 'urn:cen.eu:en16931:2017'"/>
          </ram:ID>
        </ram:GuidelineSpecifiedDocumentContextParameter>
      </rsm:ExchangedDocumentContext>

      <rsm:ExchangedDocument>
        <ram:ID><xsl:value-of select="f:s($meta/invoiceNumber)"/></ram:ID>
        <xsl:if test="$ext and exists($belegArt)">
          <ram:Name><xsl:value-of select="$belegArt"/></ram:Name>
        </xsl:if>
        <ram:TypeCode>
          <xsl:value-of select="if (empty($belegArt)) then '380'
              else if ($belegArt = ('TR', 'TS', 'TSG', 'AN', 'AB', 'AV')) then '326'
              else if ($belegArt = ('SG', 'GU', 'BG', 'AG')) then '381' else '380'"/>
        </ram:TypeCode>
        <xsl:variable name="rd" select="f:datumJMT(f:eintrag($ad, 'INVOICE_DATE'))"/>
        <xsl:if test="exists($rd)">
          <ram:IssueDateTime><udt:DateTimeString format="102"><xsl:value-of select="f:d102($rd)"/></udt:DateTimeString></ram:IssueDateTime>
        </xsl:if>
        <xsl:for-each select="$hinweise">
          <ram:IncludedNote>
            <ram:Content><xsl:value-of select="@text"/></ram:Content>
            <xsl:if test="@code != ''"><ram:SubjectCode><xsl:value-of select="@code"/></ram:SubjectCode></xsl:if>
          </ram:IncludedNote>
        </xsl:for-each>
      </rsm:ExchangedDocument>

      <rsm:SupplyChainTradeTransaction>
        <xsl:apply-templates select="$zeilen"/>
        <xsl:call-template name="kopfAgreement"/>
        <xsl:call-template name="kopfDelivery"/>
        <xsl:call-template name="kopfSettlement"/>
      </rsm:SupplyChainTradeTransaction>
    </rsm:CrossIndustryInvoice>
  </xsl:template>

  <!-- Kopf-Hinweise: GF, Belegtexte, Steuertexte -->
  <xsl:variable name="hinweise" as="element()*">
    <xsl:variable name="gf1" select="f:s($verkaeufer/managingDirector1)"/>
    <xsl:variable name="gf2" select="f:s($verkaeufer/managingDirector2)"/>
    <xsl:variable name="basis" as="element()*">
      <xsl:if test="exists($gf1) and f:hinweisAn('GF')">
        <n code="REG" text="{concat('Geschäftsführer: ', $gf1, if (exists($gf2)) then concat(', ', $gf2) else '')}"/>
      </xsl:if>
      <xsl:variable name="t" select="$inv/texts[not(@nil = 'true')]"/>
      <xsl:for-each select="(['STDTEXT', 'standardText', 'AAI'], ['FUSSTEXT', 'footerText', 'REG'], ['FREITEXT', 'freeText', ''],
                             ['IHRTEXT', 'customerText', 'SUR'], ['KOPFTEXT', 'headerText', 'ACY'], ['FACTORINGTEXT', 'factoringText', 'AAI'])">
        <xsl:variable name="def" select="."/>
        <xsl:variable name="wert" select="f:s($t/*[local-name() = $def(2)])"/>
        <xsl:if test="f:hinweisAn($def(1)) and exists($wert) and $wert != ''">
          <n code="{$def(3)}" text="{$wert}"/>
        </xsl:if>
      </xsl:for-each>
    </xsl:variable>
    <xsl:sequence select="$basis"/>
    <xsl:variable name="vorhanden" select="for $n in $basis return f:trim($n/@text)"/>
    <xsl:for-each select="distinct-values($zeilen/@steuertext)[not(. = $vorhanden)]">
      <n code="TXD" text="{.}"/>
    </xsl:for-each>
  </xsl:variable>

  <!-- Position -->
  <xsl:template match="z">
    <ram:IncludedSupplyChainTradeLineItem>
      <ram:AssociatedDocumentLineDocument>
        <ram:LineID><xsl:value-of select="@lineId"/></ram:LineID>
      </ram:AssociatedDocumentLineDocument>
      <ram:SpecifiedTradeProduct>
        <xsl:if test="@artnr"><ram:SellerAssignedID><xsl:value-of select="@artnr"/></ram:SellerAssignedID></xsl:if>
        <xsl:if test="@kdartnr"><ram:BuyerAssignedID><xsl:value-of select="@kdartnr"/></ram:BuyerAssignedID></xsl:if>
        <ram:Name><xsl:value-of select="@name"/></ram:Name>
        <xsl:if test="@beschreibung != ''"><ram:Description><xsl:value-of select="@beschreibung"/></ram:Description></xsl:if>
        <xsl:if test="@zoll">
          <ram:ApplicableProductCharacteristic>
            <ram:Description><xsl:value-of select="if ($de) then 'Zolltarifnr.' else 'Customs tariff number'"/></ram:Description>
            <ram:Value><xsl:value-of select="@zoll"/></ram:Value>
          </ram:ApplicableProductCharacteristic>
        </xsl:if>
        <xsl:if test="@herkunft"><ram:OriginTradeCountry><ram:ID><xsl:value-of select="@herkunft"/></ram:ID></ram:OriginTradeCountry></xsl:if>
      </ram:SpecifiedTradeProduct>
      <ram:SpecifiedLineTradeAgreement>
        <xsl:if test="@bestellpos and normalize-space(@bestellpos) != ''">
          <ram:BuyerOrderReferencedDocument><ram:LineID><xsl:value-of select="@bestellpos"/></ram:LineID></ram:BuyerOrderReferencedDocument>
        </xsl:if>
        <xsl:if test="@stueckRabatt">
          <ram:GrossPriceProductTradePrice>
            <ram:ChargeAmount><xsl:value-of select="f:preis(xs:decimal(@preis))"/></ram:ChargeAmount>
            <ram:BasisQuantity unitCode="{@einheit}"><xsl:value-of select="f:preis(xs:decimal(@basis))"/></ram:BasisQuantity>
            <ram:AppliedTradeAllowanceCharge>
              <ram:ChargeIndicator><udt:Indicator>false</udt:Indicator></ram:ChargeIndicator>
              <ram:ActualAmount><xsl:value-of select="f:preis(xs:decimal(@stueckRabatt))"/></ram:ActualAmount>
              <xsl:if test="$schnittstelle != 'X'"><ram:ReasonCode>60</ram:ReasonCode></xsl:if>
              <ram:Reason>Rabatt</ram:Reason>
            </ram:AppliedTradeAllowanceCharge>
          </ram:GrossPriceProductTradePrice>
        </xsl:if>
        <ram:NetPriceProductTradePrice>
          <ram:ChargeAmount><xsl:value-of select="f:preis(xs:decimal(@preis) - (@stueckRabatt/xs:decimal(.), 0)[1])"/></ram:ChargeAmount>
          <ram:BasisQuantity unitCode="{@einheit}"><xsl:value-of select="f:preis(xs:decimal(@basis))"/></ram:BasisQuantity>
        </ram:NetPriceProductTradePrice>
      </ram:SpecifiedLineTradeAgreement>
      <ram:SpecifiedLineTradeDelivery>
        <ram:BilledQuantity unitCode="{@einheit}"><xsl:value-of select="f:preis(xs:decimal(@menge))"/></ram:BilledQuantity>
      </ram:SpecifiedLineTradeDelivery>
      <ram:SpecifiedLineTradeSettlement>
        <ram:ApplicableTradeTax>
          <ram:TypeCode>VAT</ram:TypeCode>
          <xsl:if test="$profil != 'EN16931' and @grund"><ram:ExemptionReason><xsl:value-of select="@grund"/></ram:ExemptionReason></xsl:if>
          <ram:CategoryCode><xsl:value-of select="@kat"/></ram:CategoryCode>
          <xsl:if test="$profil != 'EN16931' and @grundCode"><ram:ExemptionReasonCode><xsl:value-of select="@grundCode"/></ram:ExemptionReasonCode></xsl:if>
          <ram:RateApplicablePercent><xsl:value-of select="f:betrag(if (@kat = 'Z') then 0 else xs:decimal(@satz))"/></ram:RateApplicablePercent>
        </ram:ApplicableTradeTax>
        <xsl:if test="@zeilenRabatt">
          <ram:SpecifiedTradeAllowanceCharge>
            <ram:ChargeIndicator><udt:Indicator>false</udt:Indicator></ram:ChargeIndicator>
            <ram:ActualAmount><xsl:value-of select="f:betrag(xs:decimal(@zeilenRabatt))"/></ram:ActualAmount>
            <xsl:if test="$schnittstelle != 'X'"><ram:ReasonCode>95</ram:ReasonCode></xsl:if>
            <ram:Reason>Rabatt</ram:Reason>
          </ram:SpecifiedTradeAllowanceCharge>
        </xsl:if>
        <xsl:if test="@zuschlag">
          <ram:SpecifiedTradeAllowanceCharge>
            <ram:ChargeIndicator><udt:Indicator>true</udt:Indicator></ram:ChargeIndicator>
            <ram:ActualAmount><xsl:value-of select="f:betrag(xs:decimal(@zuschlag))"/></ram:ActualAmount>
            <xsl:if test="$schnittstelle != 'X'"><ram:ReasonCode>ZZZ</ram:ReasonCode></xsl:if>
            <ram:Reason>Zuschlag</ram:Reason>
          </ram:SpecifiedTradeAllowanceCharge>
        </xsl:if>
        <ram:SpecifiedTradeSettlementLineMonetarySummation>
          <ram:LineTotalAmount><xsl:value-of select="f:betrag(xs:decimal(@netto))"/></ram:LineTotalAmount>
        </ram:SpecifiedTradeSettlementLineMonetarySummation>
      </ram:SpecifiedLineTradeSettlement>
    </ram:IncludedSupplyChainTradeLineItem>
  </xsl:template>

  <!-- Partei (getTradePartyAsXML); typ V = Verkaeufer, R = Rechnungsadresse, L = Lieferadresse -->
  <xsl:template name="partei">
    <xsl:param name="a" as="element()"/>
    <xsl:param name="typ" as="xs:string"/>
    <xsl:param name="kontakt" as="element()?" select="()"/>
    <xsl:variable name="name" select="f:s($a/companyName1)"/>
    <xsl:if test="exists(f:s($a/partyId)) and f:s($a/partyId) != ''">
      <ram:ID><xsl:value-of select="f:s($a/partyId)"/></ram:ID>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="exists(f:s($a/glnId)) and f:s($a/glnId) != ''">
        <ram:GlobalID schemeID="0088"><xsl:value-of select="f:s($a/glnId)"/></ram:GlobalID>
      </xsl:when>
      <xsl:when test="exists(f:s($a/duns)) and f:s($a/duns) != ''">
        <ram:GlobalID schemeID="0060"><xsl:value-of select="f:s($a/duns)"/></ram:GlobalID>
      </xsl:when>
    </xsl:choose>
    <xsl:if test="exists($name) and $name != ''">
      <ram:Name><xsl:value-of select="$name"/></ram:Name>
    </xsl:if>
    <xsl:if test="$typ = 'V' and exists(f:s($a/commercialRegister))">
      <ram:SpecifiedLegalOrganization>
        <ram:ID><xsl:value-of select="f:s($a/commercialRegister)"/></ram:ID>
        <xsl:if test="exists($name)"><ram:TradingBusinessName><xsl:value-of select="$name"/></ram:TradingBusinessName></xsl:if>
      </ram:SpecifiedLegalOrganization>
    </xsl:if>
    <xsl:if test="$typ != 'L'">
      <xsl:variable name="k" select="if ($typ = 'V' and exists($kontakt)) then $kontakt
          else if (exists(f:s($a/phone)) or exists(f:s($a/fax)) or exists(f:s($a/email)) or exists(f:s($a/name))) then $a else ()"/>
      <xsl:if test="exists($k) and (exists(f:s($k/name)) or exists(f:s($k/phone)) or ($ext and exists(f:s($k/fax))) or exists(f:s($k/email)))">
        <ram:DefinedTradeContact>
          <xsl:if test="exists(f:s($k/name))"><ram:PersonName><xsl:value-of select="f:s($k/name)"/></ram:PersonName></xsl:if>
          <xsl:if test="exists(f:s($k/phone))">
            <ram:TelephoneUniversalCommunication><ram:CompleteNumber><xsl:value-of select="f:s($k/phone)"/></ram:CompleteNumber></ram:TelephoneUniversalCommunication>
          </xsl:if>
          <xsl:if test="$ext and exists(f:s($k/fax))">
            <ram:FaxUniversalCommunication><ram:CompleteNumber><xsl:value-of select="f:s($k/fax)"/></ram:CompleteNumber></ram:FaxUniversalCommunication>
          </xsl:if>
          <xsl:if test="exists(f:s($k/email))">
            <ram:EmailURIUniversalCommunication><ram:URIID><xsl:value-of select="f:s($k/email)"/></ram:URIID></ram:EmailURIUniversalCommunication>
          </xsl:if>
        </ram:DefinedTradeContact>
      </xsl:if>
    </xsl:if>
    <ram:PostalTradeAddress>
      <xsl:if test="exists(f:s($a/postalCode))"><ram:PostcodeCode><xsl:value-of select="f:s($a/postalCode)"/></ram:PostcodeCode></xsl:if>
      <xsl:if test="exists(f:s($a/street))"><ram:LineOne><xsl:value-of select="f:s($a/street)"/></ram:LineOne></xsl:if>
      <xsl:if test="exists(f:s($a/companyName2))"><ram:LineTwo><xsl:value-of select="f:s($a/companyName2)"/></ram:LineTwo></xsl:if>
      <xsl:if test="exists(f:s($a/companyName3))"><ram:LineThree><xsl:value-of select="f:s($a/companyName3)"/></ram:LineThree></xsl:if>
      <xsl:if test="exists(f:s($a/city))"><ram:CityName><xsl:value-of select="f:s($a/city)"/></ram:CityName></xsl:if>
      <ram:CountryID><xsl:value-of select="f:s($a/countryIso)"/></ram:CountryID>
    </ram:PostalTradeAddress>
    <xsl:if test="$typ != 'L' and exists(f:s($a/email))">
      <ram:URIUniversalCommunication><ram:URIID schemeID="EM"><xsl:value-of select="f:s($a/email)"/></ram:URIID></ram:URIUniversalCommunication>
    </xsl:if>
    <xsl:if test="$typ != 'L' and exists(f:s($a/vatId))">
      <ram:SpecifiedTaxRegistration><ram:ID schemeID="VA"><xsl:value-of select="f:s($a/vatId)"/></ram:ID></ram:SpecifiedTaxRegistration>
    </xsl:if>
    <xsl:if test="$typ = 'V' and exists(f:s($a/taxNumber))">
      <ram:SpecifiedTaxRegistration><ram:ID schemeID="FC"><xsl:value-of select="f:s($a/taxNumber)"/></ram:ID></ram:SpecifiedTaxRegistration>
    </xsl:if>
  </xsl:template>

  <xsl:template name="kopfAgreement">
    <ram:ApplicableHeaderTradeAgreement>
      <xsl:variable name="route" select="f:s($inv/eInvoiceData[not(@nil = 'true')]/routeId)"/>
      <xsl:if test="exists($route)"><ram:BuyerReference><xsl:value-of select="$route"/></ram:BuyerReference></xsl:if>
      <ram:SellerTradeParty>
        <xsl:call-template name="partei">
          <xsl:with-param name="a" select="$verkaeufer"/>
          <xsl:with-param name="typ" select="'V'"/>
          <xsl:with-param name="kontakt" select="$inv/processor[not(@nil = 'true')]"/>
        </xsl:call-template>
      </ram:SellerTradeParty>
      <ram:BuyerTradeParty>
        <xsl:call-template name="partei">
          <xsl:with-param name="a" select="$rechnungsadresse"/>
          <xsl:with-param name="typ" select="'R'"/>
        </xsl:call-template>
      </ram:BuyerTradeParty>
      <xsl:variable name="auftrag0" select="f:s($meta/orderNumber)"/>
      <xsl:variable name="auftrag" select="if (exists($auftrag0) and starts-with($auftrag0, 'KA')) then replace($auftrag0, 'KA', 'AB') else $auftrag0"/>
      <xsl:if test="exists($auftrag) and normalize-space($auftrag) != ''">
        <ram:SellerOrderReferencedDocument><ram:IssuerAssignedID><xsl:value-of select="$auftrag"/></ram:IssuerAssignedID></ram:SellerOrderReferencedDocument>
      </xsl:if>
      <xsl:variable name="bestellung" select="f:s($meta/customerOrderNumber)"/>
      <xsl:if test="exists($bestellung) and normalize-space($bestellung) != ''">
        <ram:BuyerOrderReferencedDocument><ram:IssuerAssignedID><xsl:value-of select="$bestellung"/></ram:IssuerAssignedID></ram:BuyerOrderReferencedDocument>
      </xsl:if>
    </ram:ApplicableHeaderTradeAgreement>
  </xsl:template>

  <xsl:template name="kopfDelivery">
    <ram:ApplicableHeaderTradeDelivery>
      <xsl:variable name="manuell" select="$inv/manualDeliveryAddress[not(@nil = 'true')]"/>
      <xsl:variable name="liefer" select="if (exists($manuell) and exists(f:s($manuell/companyName1)) and f:s($manuell/companyName1) != '') then $manuell
          else $inv/deliveryAddress[not(@nil = 'true')]"/>
      <xsl:if test="exists($liefer)">
        <ram:ShipToTradeParty>
          <xsl:call-template name="partei">
            <xsl:with-param name="a" select="$liefer"/>
            <xsl:with-param name="typ" select="'L'"/>
          </xsl:call-template>
        </ram:ShipToTradeParty>
      </xsl:if>
      <xsl:variable name="ld" select="(f:isoDatum(f:s($meta/deliveryDate)), f:datumJMT(f:eintrag($meta/additionalData, 'SERVICE_DATE')))[1]"/>
      <xsl:if test="exists($ld)">
        <ram:ActualDeliverySupplyChainEvent>
          <ram:OccurrenceDateTime><udt:DateTimeString format="102"><xsl:value-of select="f:d102($ld)"/></udt:DateTimeString></ram:OccurrenceDateTime>
        </ram:ActualDeliverySupplyChainEvent>
      </xsl:if>
      <xsl:variable name="ls" select="distinct-values(for $p in $positionen[not(@nil = 'true')] return
          (for $w in f:s($p/references[not(@nil = 'true')]/deliveryNote) return if (f:leer($w)) then () else f:trim($w)))"/>
      <xsl:if test="count($ls) = 1">
        <ram:DespatchAdviceReferencedDocument><ram:IssuerAssignedID><xsl:value-of select="$ls"/></ram:IssuerAssignedID></ram:DespatchAdviceReferencedDocument>
      </xsl:if>
    </ram:ApplicableHeaderTradeDelivery>
  </xsl:template>

  <xsl:template name="kopfSettlement">
    <xsl:variable name="mandat" select="if ($lastschrift) then (for $m in f:s($rechnungsadresse/mandateReference) return f:trim($m), '')[1] else ()"/>
    <ram:ApplicableHeaderTradeSettlement>
      <xsl:if test="$lastschrift and exists($GLAEUBIGERID) and f:trim($GLAEUBIGERID) != ''">
        <ram:CreditorReferenceID><xsl:value-of select="f:trim($GLAEUBIGERID)"/></ram:CreditorReferenceID>
      </xsl:if>
      <ram:InvoiceCurrencyCode><xsl:value-of select="if (exists($waehrung)) then $waehrung else 'null'"/></ram:InvoiceCurrencyCode>

      <!-- Zahlungsmittel -->
      <xsl:choose>
        <xsl:when test="$lastschrift">
          <ram:SpecifiedTradeSettlementPaymentMeans>
            <ram:TypeCode>59</ram:TypeCode>
            <ram:Information>SEPA direct debit</ram:Information>
            <ram:PayerPartyDebtorFinancialAccount>
              <ram:IBANID><xsl:value-of select="replace(string(f:s($rechnungsadresse/iban)), ' ', '')"/></ram:IBANID>
            </ram:PayerPartyDebtorFinancialAccount>
          </ram:SpecifiedTradeSettlementPaymentMeans>
        </xsl:when>
        <xsl:otherwise>
          <xsl:variable name="name1" select="f:s($verkaeufer/companyName1)"/>
          <xsl:call-template name="konto">
            <xsl:with-param name="iban" select="f:s($verkaeufer/iban)"/>
            <xsl:with-param name="bic" select="f:s($verkaeufer/bic)"/>
            <xsl:with-param name="inhaber" select="(f:s($verkaeufer/accountName), $name1)[1]"/>
          </xsl:call-template>
          <xsl:for-each select="$verkaeufer/additionalBankAccounts[not(@nil = 'true')]/item">
            <xsl:if test="@nil = 'true' or count(value) lt 2">
              <xsl:message terminate="yes">Bankverbindung unvollstaendig</xsl:message>
            </xsl:if>
            <xsl:call-template name="konto">
              <xsl:with-param name="iban" select="f:s(value[1])"/>
              <xsl:with-param name="bic" select="f:s(value[2])"/>
              <xsl:with-param name="inhaber" select="$name1"/>
            </xsl:call-template>
          </xsl:for-each>
        </xsl:otherwise>
      </xsl:choose>

      <!-- Steuer je Kategorie und Satz -->
      <xsl:for-each-group select="$zeilen" group-by="concat(@kat, '|', xs:decimal(@satz))">
        <xsl:variable name="g" select="current-group()"/>
        <xsl:variable name="grund" select="fold-left($g[position() gt 1], string($g[1]/@grund),
            function($acc, $z) { if (normalize-space($z/@grund) = '') then $acc
                                 else if ($acc != '' and $acc != string($z/@grund)) then concat($acc, ', ', $z/@grund)
                                 else string($z/@grund) })"/>
        <xsl:variable name="mitGrund" select="@kat = ('K', 'AE', 'E', 'G', 'O')"/>
        <ram:ApplicableTradeTax>
          <ram:CalculatedAmount><xsl:value-of select="f:betrag(sum($g/xs:decimal(@steuer)))"/></ram:CalculatedAmount>
          <ram:TypeCode>VAT</ram:TypeCode>
          <xsl:if test="$mitGrund and (exists($g[1]/@grund) or $grund != '')"><ram:ExemptionReason><xsl:value-of select="$grund"/></ram:ExemptionReason></xsl:if>
          <ram:BasisAmount><xsl:value-of select="f:betrag(sum($g/xs:decimal(@netto)))"/></ram:BasisAmount>
          <ram:CategoryCode><xsl:value-of select="@kat"/></ram:CategoryCode>
          <xsl:if test="$mitGrund and $g[1]/@grundCode"><ram:ExemptionReasonCode><xsl:value-of select="$g[1]/@grundCode"/></ram:ExemptionReasonCode></xsl:if>
          <ram:RateApplicablePercent><xsl:value-of select="f:betrag(xs:decimal(@satz))"/></ram:RateApplicablePercent>
        </ram:ApplicableTradeTax>
      </xsl:for-each-group>

      <xsl:call-template name="zahlungsbedingungen">
        <xsl:with-param name="mandat" select="$mandat"/>
      </xsl:call-template>

      <ram:SpecifiedTradeSettlementHeaderMonetarySummation>
        <ram:LineTotalAmount><xsl:value-of select="f:betrag($summeZeilen)"/></ram:LineTotalAmount>
        <ram:ChargeTotalAmount>0.00</ram:ChargeTotalAmount>
        <ram:AllowanceTotalAmount>0.00</ram:AllowanceTotalAmount>
        <ram:TaxBasisTotalAmount><xsl:value-of select="f:betrag($steuerBasis)"/></ram:TaxBasisTotalAmount>
        <ram:TaxTotalAmount currencyID="{if (exists($waehrung)) then $waehrung else 'null'}"><xsl:value-of select="f:betrag($gesamt - $steuerBasis)"/></ram:TaxTotalAmount>
        <xsl:if test="exists($rundung)"><ram:RoundingAmount><xsl:value-of select="f:betrag($rundung)"/></ram:RoundingAmount></xsl:if>
        <ram:GrandTotalAmount><xsl:value-of select="f:betrag($gesamt)"/></ram:GrandTotalAmount>
        <ram:TotalPrepaidAmount><xsl:value-of select="f:betrag($vorauszahlung2)"/></ram:TotalPrepaidAmount>
        <ram:DuePayableAmount><xsl:value-of select="f:betrag($gesamt - $vorauszahlung2 + ($rundung, 0)[1])"/></ram:DuePayableAmount>
      </ram:SpecifiedTradeSettlementHeaderMonetarySummation>

      <!-- Rechnungsbezuege: Ursprungsrechnung, dann Anzahlungsrechnungen -->
      <xsl:variable name="ur" select="f:s($meta/originalInvoice)"/>
      <xsl:if test="exists($ur) and normalize-space($ur) != ''">
        <ram:InvoiceReferencedDocument><ram:IssuerAssignedID><xsl:value-of select="$ur"/></ram:IssuerAssignedID></ram:InvoiceReferencedDocument>
      </xsl:if>
      <xsl:for-each select="$anzahlungen">
        <xsl:variable name="r" select="@rechnung"/>
        <xsl:variable name="i" select="position()"/>
        <xsl:if test="not(exists($ur) and f:trim($ur) = $r) and empty($anzahlungen[position() lt $i][@rechnung = $r])">
          <ram:InvoiceReferencedDocument>
            <ram:IssuerAssignedID><xsl:value-of select="$r"/></ram:IssuerAssignedID>
            <xsl:if test="@datum">
              <ram:FormattedIssueDateTime><qdt:DateTimeString format="102"><xsl:value-of select="@datum"/></qdt:DateTimeString></ram:FormattedIssueDateTime>
            </xsl:if>
          </ram:InvoiceReferencedDocument>
        </xsl:if>
      </xsl:for-each>

      <!-- BT-19 Kontierung des Kaeufers -->
      <xsl:if test="exists($ACCOUNTINGREF) and f:trim($ACCOUNTINGREF) != ''">
        <xsl:variable name="feld" select="upper-case(f:trim($ACCOUNTINGREF))"/>
        <xsl:variable name="t" select="$inv/texts[not(@nil = 'true')]"/>
        <xsl:variable name="el" select="map{'STDTEXT':'standardText', 'FUSSTEXT':'footerText', 'FREITEXT':'freeText',
            'IHRTEXT':'customerText', 'KOPFTEXT':'headerText', 'FACTORINGTEXT':'factoringText'}($feld)"/>
        <xsl:variable name="w0" select="if (exists($el)) then f:s($t/*[local-name() = $el]) else ()"/>
        <xsl:variable name="w1" select="if (exists($w0) and $w0 != '') then $w0 else ()"/>
        <xsl:variable name="wert" select="if (empty($w1) and $feld = 'IHRTEXT') then f:s($t/customerReference) else $w1"/>
        <xsl:variable name="kurz" select="if (exists($wert)) then f:trim(replace($wert, '\s+', ' ')) else ''"/>
        <xsl:if test="$kurz != ''">
          <ram:ReceivableSpecifiedTradeAccountingAccount><ram:ID><xsl:value-of select="$kurz"/></ram:ID></ram:ReceivableSpecifiedTradeAccountingAccount>
        </xsl:if>
      </xsl:if>

      <!-- geleistete Anzahlungen, nur EXTENDED -->
      <xsl:if test="$ext">
        <xsl:for-each-group select="$anzahlungen" group-by="concat(@rechnung, '|', xs:decimal(@satz), '|', @kat)">
          <ram:SpecifiedAdvancePayment>
            <ram:PaidAmount><xsl:value-of select="f:betrag(sum(current-group()/xs:decimal(@brutto)))"/></ram:PaidAmount>
            <ram:IncludedTradeTax>
              <ram:CalculatedAmount><xsl:value-of select="f:betrag(sum(current-group()/xs:decimal(@steuer)))"/></ram:CalculatedAmount>
              <ram:TypeCode>VAT</ram:TypeCode>
              <ram:CategoryCode><xsl:value-of select="@kat"/></ram:CategoryCode>
              <ram:RateApplicablePercent><xsl:value-of select="f:betrag(xs:decimal(@satz))"/></ram:RateApplicablePercent>
            </ram:IncludedTradeTax>
            <ram:InvoiceSpecifiedReferencedDocument>
              <ram:IssuerAssignedID><xsl:value-of select="@rechnung"/></ram:IssuerAssignedID>
              <xsl:if test="@datum">
                <ram:FormattedIssueDateTime><qdt:DateTimeString format="102"><xsl:value-of select="@datum"/></qdt:DateTimeString></ram:FormattedIssueDateTime>
              </xsl:if>
            </ram:InvoiceSpecifiedReferencedDocument>
          </ram:SpecifiedAdvancePayment>
        </xsl:for-each-group>
      </xsl:if>
    </ram:ApplicableHeaderTradeSettlement>
  </xsl:template>

  <xsl:template name="konto">
    <xsl:param name="iban" as="xs:string?"/>
    <xsl:param name="bic" as="xs:string?"/>
    <xsl:param name="inhaber" as="xs:string?"/>
    <ram:SpecifiedTradeSettlementPaymentMeans>
      <ram:TypeCode>58</ram:TypeCode>
      <xsl:if test="exists($bic)"><ram:Information>SEPA credit transfer</ram:Information></xsl:if>
      <xsl:if test="exists($iban)">
        <ram:PayeePartyCreditorFinancialAccount>
          <ram:IBANID><xsl:value-of select="$iban"/></ram:IBANID>
          <xsl:if test="exists($inhaber)"><ram:AccountName><xsl:value-of select="$inhaber"/></ram:AccountName></xsl:if>
        </ram:PayeePartyCreditorFinancialAccount>
      </xsl:if>
      <xsl:if test="exists($bic)">
        <ram:PayeeSpecifiedCreditorFinancialInstitution><ram:BICID><xsl:value-of select="$bic"/></ram:BICID></ram:PayeeSpecifiedCreditorFinancialInstitution>
      </xsl:if>
    </ram:SpecifiedTradeSettlementPaymentMeans>
  </xsl:template>

  <!-- Skontozeile fuer X/E (BR-DE-18) -->
  <xsl:function name="f:skontoZeile" as="xs:string">
    <xsl:param name="tage" as="xs:string?"/>
    <xsl:param name="prozent" as="xs:string?"/>
    <xsl:variable name="t" select="f:trim($tage)"/>
    <xsl:variable name="p" select="f:trim($prozent)"/>
    <xsl:sequence select="
        if (empty($tage) or empty($prozent) or $t = '' or $p = '') then ''
        else if (not(f:istZahl($p)) or not(f:istZahl($t))) then ''
        else if (f:d($p) = 0) then ''
        else concat('#SKONTO#TAGE=', xs:integer(f:d($t)), '#PROZENT=', f:fmt(f:d($p), 2), '#&#10;')"/>
  </xsl:function>

  <xsl:template name="zahlungsbedingungen">
    <xsl:param name="mandat" as="xs:string?"/>
    <xsl:variable name="zb" select="$inv/paymentTerms[not(@nil = 'true')]"/>
    <xsl:choose>
      <xsl:when test="empty($zb)">
        <ram:SpecifiedTradePaymentTerms>
          <xsl:if test="exists($mandat)"><ram:DirectDebitMandateID><xsl:value-of select="$mandat"/></ram:DirectDebitMandateID></xsl:if>
        </ram:SpecifiedTradePaymentTerms>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="ad" select="$zb/additionalData"/>
        <xsl:variable name="text" select="f:s($zb/paymentTermsText)"/>
        <xsl:variable name="netto" select="f:eintrag($ad, 'NETTODATUM')"/>
        <xsl:variable name="p1" select="f:eintrag($ad, 'PROZENTSKONTO1')"/>
        <xsl:variable name="t1" select="f:eintrag($ad, 'SKONTOTAGE1')"/>
        <xsl:variable name="p2" select="f:eintrag($ad, 'PROZENTSKONTO2')"/>
        <xsl:variable name="t2" select="f:eintrag($ad, 'SKONTOTAGE2')"/>
        <!-- Bedingung 0 -->
        <xsl:variable name="beschr" as="xs:string">
          <xsl:variable name="t0" select="string($text)"/>
          <xsl:variable name="sk" select="if ($nurEineZB) then concat(f:skontoZeile($t1, $p1), f:skontoZeile($t2, $p2)) else ''"/>
          <xsl:sequence select="if ($sk = '') then $t0 else concat($t0, if ($t0 != '' and not(ends-with($t0, '&#10;'))) then '&#10;' else '', $sk)"/>
        </xsl:variable>
        <xsl:variable name="faellig" select="if (exists($ad/entry[@key = 'NETTODATUM'][not(@nil = 'true')])) then f:datumZeit($netto) else f:isoDatum(f:s($zb/valueDate))"/>
        <ram:SpecifiedTradePaymentTerms>
          <xsl:if test="f:trim($beschr) != ''"><ram:Description><xsl:value-of select="$beschr"/></ram:Description></xsl:if>
          <xsl:if test="exists($faellig)">
            <ram:DueDateDateTime><udt:DateTimeString format="102"><xsl:value-of select="f:d102($faellig)"/></udt:DateTimeString></ram:DueDateDateTime>
          </xsl:if>
          <xsl:if test="exists($mandat)"><ram:DirectDebitMandateID><xsl:value-of select="$mandat"/></ram:DirectDebitMandateID></xsl:if>
        </ram:SpecifiedTradePaymentTerms>
        <!-- Skonto als eigene Bedingung, nur EXTENDED -->
        <xsl:if test="not($nurEineZB)">
          <xsl:for-each select="([1, $p1, $t1], [2, $p2, $t2])">
            <xsl:variable name="s" select="."/>
            <xsl:if test="exists($s(2)) and exists($s(3)) and $s(2) != '' and $s(3) != ''">
              <ram:SpecifiedTradePaymentTerms>
                <ram:Description><xsl:value-of select="concat(if (exists($text)) then $text else 'null', ' - SKONTO ', $s(1), ' - ', $s(2), '%')"/></ram:Description>
                <xsl:if test="exists($mandat)"><ram:DirectDebitMandateID><xsl:value-of select="$mandat"/></ram:DirectDebitMandateID></xsl:if>
                <ram:ApplicableTradePaymentDiscountTerms>
                  <ram:BasisAmount><xsl:value-of select="f:betrag($gesamt)"/></ram:BasisAmount>
                  <ram:CalculationPercent><xsl:value-of select="f:bdString($s(2))"/></ram:CalculationPercent>
                </ram:ApplicableTradePaymentDiscountTerms>
              </ram:SpecifiedTradePaymentTerms>
            </xsl:if>
          </xsl:for-each>
        </xsl:if>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>
</xsl:stylesheet>
