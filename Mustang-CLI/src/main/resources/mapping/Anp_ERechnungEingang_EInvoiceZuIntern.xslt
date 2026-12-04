<?xml version="1.0" encoding="UTF-8"?>
<!--
  This file is part of Featurepack E-Rechnung VT
  Copyright by AM - Consulting GmbH 2025
  License under /AppServer/XML/License-AMC.txt

  CUSTOM:AMC/MEB:30.11.2026:V3.0 - Standard-Mapping Eingang Schritt 1:
  E-Rechnung (CII = ZUGFeRD/Factur-X/XRechnung CII, oder UBL Invoice/CreditNote) nach Zwischenformat V3
  (invoice version="3"). Danach erzeugt das Jar daraus das einfache Rechnungs-XML (<RECHNUNG>), das
  Schritt 2 (Anp_ERechnungKiMapping.xslt / Anp_ERechnungEKMapping.xslt) in APplus weiterverarbeitet.

  Bildet den bisherigen Java-Weg nach (Mustang ZUGFeRDInvoiceImporter + MustangToInternProcessor),
  einschliesslich seiner Eigenheiten (z.B. bei mehreren Angaben gewinnt meist die letzte, Texte
  werden teils ungetrimmt uebernommen, Datumsangaben werden nachsichtig gelesen). Gleichheit wird mit
  "PRUEFE_EINGANG ... EMAPPING1 DEFAULT" gegen den Java-Weg nachgewiesen.

  Anpassen: Kopie dieser Datei unter AppServer/XML ablegen und im SysConf als Eingangs-Mapping eintragen.
  Ausgabe: nur die Felder, die gesetzt werden; nicht ausgegebene Felder behalten den Vorgabewert.
-->
<xsl:stylesheet version="3.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:f="urn:amc:erechnung:funktionen"
    exclude-result-prefixes="xs f">

  <xsl:output method="xml" encoding="UTF-8" indent="no"/>

  <!-- ================================================================== -->
  <!-- Grundfunktionen                                                     -->
  <!-- ================================================================== -->

  <!-- direkte Kinder nach lokalem Namen -->
  <xsl:function name="f:k" as="element()*">
    <xsl:param name="e" as="node()*"/>
    <xsl:param name="namen" as="xs:string*"/>
    <xsl:sequence select="$e/*[local-name() = $namen]"/>
  </xsl:function>

  <!-- NodeMap.getAsNodeMap: erstes passendes Kind, nur wenn es Kindknoten hat -->
  <xsl:function name="f:km" as="element()?">
    <xsl:param name="e" as="node()*"/>
    <xsl:param name="namen" as="xs:string*"/>
    <xsl:sequence select="f:k($e, $namen)[1][node()]"/>
  </xsl:function>

  <!-- Java String.trim() (XML kennt nur diese Steuerzeichen) -->
  <xsl:function name="f:trim" as="xs:string">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="replace(string($s), '^\s+|\s+$', '')"/>
  </xsl:function>

  <!-- XMLTools.trimOrNull -->
  <xsl:function name="f:tn" as="xs:string?">
    <xsl:param name="n" as="node()?"/>
    <xsl:sequence select="if (exists($n)) then f:trim(string($n)) else ()"/>
  </xsl:function>

  <!-- Node.getFirstChild().getNodeValue(): Text/Kommentar liefern ihren Wert, ein Element null -->
  <xsl:function name="f:erstesKind" as="xs:string?">
    <xsl:param name="e" as="element()"/>
    <xsl:variable name="n" select="$e/node()[1]"/>
    <xsl:sequence select="if ($n instance of element()) then () else string($n)"/>
  </xsl:function>

  <xsl:function name="f:istZahl" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="exists($s) and matches($s, '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$')"/>
  </xsl:function>

  <!-- new BigDecimal(s): ungueltig = Abbruch wie in Java -->
  <xsl:function name="f:zahl" as="xs:string">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:param name="was" as="xs:string"/>
    <xsl:if test="not(f:istZahl($s))">
      <xsl:message terminate="yes">Ungueltige Zahl in <xsl:value-of select="$was"/>: '<xsl:value-of select="$s"/>'</xsl:message>
    </xsl:if>
    <xsl:sequence select="$s"/>
  </xsl:function>

  <!-- Pflichtzahl pruefen (Abbruch wie new BigDecimal in Java). Als Template, damit die Pruefung sicher ausgefuehrt wird. -->
  <xsl:template name="zahlPflicht">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:param name="was" as="xs:string"/>
    <xsl:if test="not(f:istZahl($s))">
      <xsl:message terminate="yes">Ungueltige Zahl in <xsl:value-of select="$was"/>: '<xsl:value-of select="$s"/>'</xsl:message>
    </xsl:if>
  </xsl:template>

  <!-- NodeMap.getAsBigDecimal: getrimmt, ungueltig = nicht vorhanden -->
  <xsl:function name="f:bdOpt" as="xs:string?">
    <xsl:param name="n" as="node()?"/>
    <xsl:variable name="t" select="f:tn($n)"/>
    <xsl:sequence select="if (f:istZahl($t)) then $t else ()"/>
  </xsl:function>

  <xsl:function name="f:p10" as="xs:integer">
    <xsl:param name="n" as="xs:integer"/>
    <xsl:sequence select="xs:integer(concat('1', string-join(for $i in 1 to $n return '0', '')))"/>
  </xsl:function>

  <!-- Skala einer gueltigen Zahl (wie BigDecimal.scale()) -->
  <xsl:function name="f:skala" as="xs:integer">
    <xsl:param name="s" as="xs:string"/>
    <xsl:variable name="mant" select="replace($s, '[eE].*$', '')"/>
    <xsl:variable name="exp" select="if (matches($s, '[eE]')) then xs:integer(replace(replace($s, '^.*[eE]', ''), '^\+', '')) else 0"/>
    <xsl:sequence select="string-length(substring-after($mant, '.')) - $exp"/>
  </xsl:function>

  <!-- Wert einer gueltigen Zahl -->
  <xsl:function name="f:wert" as="xs:decimal">
    <xsl:param name="s" as="xs:string"/>
    <xsl:variable name="mant" select="replace(replace($s, '[eE].*$', ''), '^\+', '')"/>
    <xsl:variable name="m0" select="replace($mant, '\.$', '')"/>
    <xsl:variable name="m" select="xs:decimal(if (starts-with($m0, '.')) then concat('0', $m0) else if (starts-with($m0, '-.')) then concat('-0', substring($m0, 2)) else $m0)"/>
    <xsl:variable name="exp" select="if (matches($s, '[eE]')) then xs:integer(replace(replace($s, '^.*[eE]', ''), '^\+', '')) else 0"/>
    <xsl:sequence select="if ($exp ge 0) then $m * f:p10($exp) else $m div f:p10(-$exp)"/>
  </xsl:function>

  <!-- Zahl (Wert, Skala) als Text, den new BigDecimal(...) genau so wieder einliest -->
  <xsl:function name="f:bd" as="xs:string">
    <xsl:param name="x" as="xs:decimal"/>
    <xsl:param name="skala" as="xs:integer"/>
    <xsl:choose>
      <xsl:when test="$skala lt 0">
        <xsl:sequence select="concat(string(xs:integer($x div f:p10(-$skala))), 'E+', -$skala)"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="s" select="string(abs($x))"/>
        <xsl:variable name="g" select="if (contains($s, '.')) then substring-before($s, '.') else $s"/>
        <xsl:variable name="b" select="substring-after($s, '.')"/>
        <xsl:variable name="b2" select="concat($b, string-join(for $i in string-length($b) + 1 to $skala return '0', ''))"/>
        <xsl:sequence select="concat(if ($x lt 0) then '-' else '', $g, if ($skala gt 0) then concat('.', $b2) else '')"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- a.divide(b, n, HALF_UP) -->
  <xsl:function name="f:div" as="xs:decimal">
    <xsl:param name="a" as="xs:decimal"/>
    <xsl:param name="b" as="xs:decimal"/>
    <xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="k" select="max((string-length(substring-after(string($a), '.')), string-length(substring-after(string($b), '.'))))"/>
    <xsl:variable name="ai" select="xs:integer(abs($a) * f:p10($k))"/>
    <xsl:variable name="bi" select="xs:integer(abs($b) * f:p10($k))"/>
    <xsl:variable name="z" select="$ai * f:p10($n)"/>
    <xsl:variable name="q" select="$z idiv $bi"/>
    <xsl:variable name="r" select="$z mod $bi"/>
    <xsl:variable name="q2" select="if (2 * $r ge $bi) then $q + 1 else $q"/>
    <xsl:sequence select="(if (($a lt 0) != ($b lt 0)) then -$q2 else $q2) div f:p10($n)"/>
  </xsl:function>

  <!-- ================================================================== -->
  <!-- Datum (SimpleDateFormat lenient nachgebildet)                       -->
  <!-- ================================================================== -->

  <!-- Kalender lenient: Monat/Tag duerfen ueberlaufen -->
  <xsl:function name="f:tag" as="xs:date?">
    <xsl:param name="j" as="xs:integer"/>
    <xsl:param name="m" as="xs:integer"/>
    <xsl:param name="t" as="xs:integer"/>
    <xsl:try>
      <xsl:variable name="basis" select="xs:date(concat(format-integer($j, '0000'), '-01-01'))"/>
      <xsl:variable name="mon" select="$basis + xs:yearMonthDuration(concat(if ($m - 1 lt 0) then '-' else '', 'P', abs($m - 1), 'M'))"/>
      <xsl:sequence select="$mon + xs:dayTimeDuration(concat(if ($t - 1 lt 0) then '-' else '', 'P', abs($t - 1), 'D'))"/>
      <xsl:catch><xsl:sequence select="()"/></xsl:catch>
    </xsl:try>
  </xsl:function>

  <!-- Feld fester Breite (aneinanderstossende Zahlenfelder): genau w Zeichen, fuehrende Leerzeichen/Tabs erlaubt -->
  <xsl:function name="f:fest" as="xs:integer?">
    <xsl:param name="s" as="xs:string"/>
    <xsl:variable name="t" select="replace($s, '^[ &#9;]+', '')"/>
    <xsl:sequence select="if (matches($t, '^-?[0-9]+$')) then xs:integer($t) else ()"/>
  </xsl:function>

  <!-- parseDate(s, "yyyyMMdd") -->
  <xsl:function name="f:ymd" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:variable name="j" select="if (string-length($s) ge 4) then f:fest(substring($s, 1, 4)) else ()"/>
    <xsl:variable name="m" select="if (string-length($s) ge 6) then f:fest(substring($s, 5, 2)) else ()"/>
    <xsl:variable name="rest" select="replace(substring(string($s), 7), '^[ &#9;]+', '')"/>
    <xsl:variable name="t" select="if (matches($rest, '^-?[0-9]')) then xs:integer(replace($rest, '^(-?[0-9]+).*$', '$1', 's')) else ()"/>
    <xsl:sequence select="if (exists($j) and exists($m) and exists($t)) then f:tag($j, $m, $t) else ()"/>
  </xsl:function>

  <!-- parseDate(s, "yyyy-MM-dd") -->
  <xsl:function name="f:iso" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:variable name="re" select="'^[ &#9;]*(-?[0-9]+)-[ &#9;]*(-?[0-9]+)-[ &#9;]*(-?[0-9]+)'"/>
    <xsl:sequence select="if (matches(string($s), $re)) then
        f:tag(xs:integer(replace($s, concat($re, '.*$'), '$1', 's')), xs:integer(replace($s, concat($re, '.*$'), '$2', 's')),
              xs:integer(replace($s, concat($re, '.*$'), '$3', 's')))
        else ()"/>
  </xsl:function>

  <!-- XMLTools.tryDate: mit '-' ISO, sonst yyyyMMdd; nicht getrimmt -->
  <xsl:function name="f:tryDate" as="xs:date?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="if (empty($s)) then () else if (contains($s, '-')) then f:iso($s) else f:ymd($s)"/>
  </xsl:function>

  <!-- ================================================================== -->
  <!-- Dokument                                                            -->
  <!-- ================================================================== -->

  <xsl:variable name="wurzel" select="/*"/>
  <xsl:variable name="ubl" select="local-name($wurzel) = ('Invoice', 'CreditNote')"/>
  <xsl:variable name="alle" select="//*"/>
  <xsl:function name="f:ueberall" as="element()*">
    <xsl:param name="namen" as="xs:string*"/>
    <xsl:sequence select="$alle[local-name() = $namen]"/>
  </xsl:function>

  <xsl:variable name="exchDocs" select="f:ueberall(('ExchangedDocument', 'HeaderExchangedDocument'))"/>
  <xsl:variable name="settlements" select="f:ueberall(('ApplicableHeaderTradeSettlement', 'ApplicableSupplyChainTradeSettlement'))"/>
  <xsl:variable name="agreements" select="f:ueberall('ApplicableHeaderTradeAgreement')"/>
  <xsl:variable name="zeilen" select="f:ueberall(('IncludedSupplyChainTradeLineItem', 'InvoiceLine', 'CreditNoteLine'))"/>

  <!-- Waehrung: roher Text des ersten Treffers (extractString) -->
  <xsl:variable name="waehrung" select="string((f:k(f:ueberall('ApplicableHeaderTradeSettlement'), 'InvoiceCurrencyCode') | f:ueberall('DocumentCurrencyCode'))[1])"/>
  <xsl:variable name="steuerWaehrung" select="string(f:k(f:ueberall('ApplicableHeaderTradeSettlement'), 'TaxCurrencyCode')[1])"/>

  <!-- Rechnungsnummer -->
  <xsl:variable name="nummer" select="if ($ubl) then f:trim(string(f:k($wurzel, 'ID')[1]))
      else (for $i in f:k($exchDocs, 'ID')[last()] return f:trim(string($i)), '')[1]"/>

  <xsl:variable name="typCode" as="xs:string?" select="if ($ubl) then f:trim(string((f:k($wurzel[local-name() = 'Invoice'], 'InvoiceTypeCode') | f:k($wurzel[local-name() = 'CreditNote'], 'CreditNoteTypeCode'))[1]))
      else f:tn(f:k($exchDocs, 'TypeCode')[last()])"/>

  <xsl:variable name="rechnungsDatum" as="xs:date?">
    <xsl:choose>
      <xsl:when test="$ubl">
        <xsl:variable name="s" select="f:trim(string(f:k($wurzel, 'IssueDate')[1]))"/>
        <xsl:sequence select="if ($s != '') then f:iso($s) else ()"/>
      </xsl:when>
      <xsl:otherwise>
        <!-- jedes IssueDateTime/DateTimeString ueberschreibt -->
        <xsl:variable name="d" select="f:k(f:k($exchDocs, 'IssueDateTime'), 'DateTimeString')[last()]"/>
        <xsl:sequence select="if (exists($d)) then f:ymd(f:tn($d)) else ()"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:variable>

  <xsl:variable name="lieferDatum" as="xs:date?">
    <xsl:variable name="cii" select="f:k(f:k(f:k(f:ueberall(('ApplicableHeaderTradeDelivery', 'Delivery')), 'ActualDeliverySupplyChainEvent'), 'OccurrenceDateTime'), 'DateTimeString')[last()]"/>
    <xsl:variable name="ublD" select="if ($ubl) then f:trim(string(f:k(f:ueberall('Delivery'), 'ActualDeliveryDate')[1])) else ''"/>
    <xsl:sequence select="if (exists($cii)) then f:ymd(f:tn($cii)) else if ($ublD != '') then f:iso($ublD) else ()"/>
  </xsl:variable>

  <!-- ReferencedDocument.fromNode: IssuerAssignedID (nicht leer) -->
  <xsl:function name="f:refId" as="xs:string?">
    <xsl:param name="e" as="element()?"/>
    <xsl:variable name="i" select="f:k($e, ('IssuerAssignedID', 'ID'))[1]"/>
    <xsl:sequence select="if (exists($i) and not(matches(string($i), '^\s*$'))) then string($i) else ()"/>
  </xsl:function>

  <xsl:function name="f:refDatum" as="xs:date?">
    <xsl:param name="e" as="element()?"/>
    <xsl:variable name="d1" select="f:k(f:km($e, 'FormattedIssueDateTime'), 'DateTimeString')[1]"/>
    <xsl:variable name="v1" select="if (exists($d1) and exists($d1/node())) then f:tryDate(f:erstesKind($d1)) else ()"/>
    <xsl:variable name="ud" select="f:k($e, 'IssueDate')[1]"/>
    <xsl:sequence select="if (exists($ud)) then f:tryDate(string($ud)) else $v1"/>
  </xsl:function>

  <!-- Bestellbezug Kaeufer/Verkaeufer: letzte Vereinbarung mit nicht leerem Dokument, sonst OrderReference -->
  <xsl:variable name="kaeuferBestellung" select="(for $a in $agreements return f:k($a, 'BuyerOrderReferencedDocument')[1][node()])[last()]"/>
  <xsl:variable name="verkaeuferBestellung" select="(for $a in $agreements return f:k($a, 'SellerOrderReferencedDocument')[1][node()])[last()]"/>
  <xsl:variable name="kundenBestellNr" as="xs:string?">
    <xsl:choose>
      <xsl:when test="exists($kaeuferBestellung)"><xsl:sequence select="f:refId($kaeuferBestellung)"/></xsl:when>
      <xsl:otherwise>
        <xsl:variable name="s" select="string(f:k(f:ueberall('OrderReference'), 'ID')[1])"/>
        <xsl:sequence select="if ($s != '' and not(matches($s, '^\s*$'))) then $s else ()"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:variable>
  <xsl:variable name="auftragsNr" as="xs:string?">
    <xsl:choose>
      <xsl:when test="exists($verkaeuferBestellung)"><xsl:sequence select="f:refId($verkaeuferBestellung)"/></xsl:when>
      <xsl:otherwise>
        <xsl:variable name="s" select="string(f:k(f:ueberall('OrderReference'), 'SalesOrderID')[1])"/>
        <xsl:sequence select="if ($s != '' and not(matches($s, '^\s*$'))) then $s else ()"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:variable>
  <xsl:variable name="bestellDatum" select="if (exists($kaeuferBestellung)) then f:refDatum($kaeuferBestellung) else ()"/>

  <!-- Vorrechnung: erster Eintrag der Liste (UBL BillingReference, dann CII InvoiceReferencedDocument) -->
  <xsl:variable name="rechnungsBezuege" select="(f:k(f:ueberall('BillingReference'), ('InvoiceDocumentReference', 'CreditNoteDocumentReference')), f:ueberall('InvoiceReferencedDocument'))"/>

  <xsl:variable name="leitwegId" select="f:tn(f:ueberall('BuyerReference')[1])"/>

  <!-- ================================================================== -->
  <!-- Parteien                                                            -->
  <!-- ================================================================== -->

  <!-- Contact(NodeList): Ergebnis-Element mit gesetzten Feldern (Element mit nil = auf null gesetzt) -->
  <xsl:function name="f:kontakt" as="element(k)">
    <xsl:param name="c" as="element()"/>
    <k>
      <xsl:variable name="n" select="$c/*[local-name() = ('PersonName', 'Name') and exists(node())][last()]"/>
      <xsl:if test="exists($n)">
        <xsl:variable name="w" select="f:erstesKind($n)"/>
        <name><xsl:if test="empty($w)"><xsl:attribute name="nil">true</xsl:attribute></xsl:if><xsl:value-of select="$w"/></name>
      </xsl:if>
      <xsl:for-each select="(f:k(f:k($c, 'TelephoneUniversalCommunication'), 'CompleteNumber') | f:k($c, 'Telephone'))[last()]">
        <phone><xsl:value-of select="."/></phone>
      </xsl:for-each>
      <xsl:for-each select="(f:k(f:k($c, 'FaxUniversalCommunication'), 'CompleteNumber') | f:k($c, 'Telefax'))[last()]">
        <fax><xsl:value-of select="."/></fax>
      </xsl:for-each>
      <xsl:for-each select="(f:k(f:k($c, 'EmailURIUniversalCommunication'), 'URIID') | f:k($c, 'ElectronicMail'))[last()]">
        <email><xsl:value-of select="."/></email>
      </xsl:for-each>
    </k>
  </xsl:function>

  <!-- TradeParty(NodeList) als Element: Felder name, add1, add2, street, city, zip, country, gidScheme/gid,
       mailScheme/mail, vat, tax, kontakt -->
  <xsl:function name="f:partei" as="element(p)">
    <xsl:param name="knoten" as="element()*"/>
    <p>
      <xsl:choose>
        <xsl:when test="local-name($knoten[1]) = 'Party'">
          <xsl:variable name="party" select="$knoten[local-name() = 'Party']"/>
          <xsl:for-each select="(f:k(f:k($party, 'PartyName'), 'Name') | f:k(f:k($party, 'PostalAddress'), 'Name'))[last()]"><name><xsl:value-of select="."/></name></xsl:for-each>
          <xsl:for-each select="f:k($party, 'EndpointID')[@schemeID = ('EM', '0225')][last()]"><mail scheme="{@schemeID}"><xsl:value-of select="."/></mail></xsl:for-each>
          <xsl:for-each select="f:k(f:k($party, 'PartyIdentification'), 'ID')[@schemeID][last()]"><gid scheme="{@schemeID}"><xsl:value-of select="."/></gid></xsl:for-each>
          <xsl:variable name="steuer" as="element()*">
            <xsl:for-each select="f:k($party, 'PartyTaxScheme')">
              <xsl:variable name="pts" select="."/>
              <xsl:for-each select="f:k($pts, 'TaxScheme')">
                <xsl:variable name="cid" select="f:k($pts, 'CompanyID')[. &lt;&lt; current()][last()]"/>
                <xsl:for-each select="*">
                  <xsl:element name="{if (string(.) = ('FC', 'NOVAT')) then 'tax' else 'vat'}">
                    <xsl:choose>
                      <xsl:when test="exists($cid)"><xsl:value-of select="$cid"/></xsl:when>
                      <xsl:otherwise><xsl:attribute name="nil">true</xsl:attribute></xsl:otherwise>
                    </xsl:choose>
                  </xsl:element>
                </xsl:for-each>
              </xsl:for-each>
            </xsl:for-each>
          </xsl:variable>
          <xsl:sequence select="$steuer[self::vat][last()], $steuer[self::tax][last()]"/>
          <xsl:variable name="post" select="f:k($party, 'PostalAddress')"/>
          <xsl:for-each select="f:k($post, 'StreetName')[last()]"><street><xsl:value-of select="."/></street></xsl:for-each>
          <xsl:for-each select="f:k($post, 'AdditionalStreetName')[last()]"><add1><xsl:value-of select="."/></add1></xsl:for-each>
          <xsl:for-each select="f:k(f:k($post, 'AddressLine'), 'Line')[last()]"><add2><xsl:value-of select="."/></add2></xsl:for-each>
          <xsl:for-each select="f:k($post, 'CityName')[last()]"><city><xsl:value-of select="."/></city></xsl:for-each>
          <xsl:for-each select="f:k($post, 'PostalZone')[last()]"><zip><xsl:value-of select="."/></zip></xsl:for-each>
          <xsl:for-each select="f:k(f:k($post, 'Country'), 'IdentificationCode')[last()]"><country><xsl:value-of select="."/></country></xsl:for-each>
          <xsl:for-each select="f:k($party, 'Contact')[last()]"><xsl:sequence select="f:kontakt(.)"/></xsl:for-each>
        </xsl:when>
        <xsl:otherwise>
          <xsl:for-each select="f:k($knoten, 'Name')[last()]"><name><xsl:value-of select="."/></name></xsl:for-each>
          <xsl:for-each select="f:k($knoten, 'GlobalID')[@schemeID][last()]"><gid scheme="{@schemeID}"><xsl:value-of select="."/></gid></xsl:for-each>
          <xsl:for-each select="f:k($knoten, 'DefinedTradeContact')[last()]"><xsl:sequence select="f:kontakt(.)"/></xsl:for-each>
          <xsl:variable name="post" select="f:k($knoten, 'PostalTradeAddress')"/>
          <xsl:for-each select="f:k($post, 'LineOne')[last()]"><street><xsl:value-of select="."/></street></xsl:for-each>
          <xsl:for-each select="f:k($post, 'LineTwo')[last()]"><add1><xsl:value-of select="."/></add1></xsl:for-each>
          <xsl:for-each select="f:k($post, 'LineThree')[last()]"><add2><xsl:value-of select="."/></add2></xsl:for-each>
          <xsl:for-each select="f:k($post, 'CityName')[last()]"><city><xsl:value-of select="."/></city></xsl:for-each>
          <xsl:for-each select="f:k($post, 'PostcodeCode')[last()]"><zip><xsl:value-of select="."/></zip></xsl:for-each>
          <xsl:for-each select="f:k($post, 'CountryID')[last()]"><country><xsl:value-of select="."/></country></xsl:for-each>
          <xsl:for-each select="f:k(f:k($knoten, 'URIUniversalCommunication'), 'URIID')[@schemeID = ('EM', '0225')][last()]"><mail scheme="{@schemeID}"><xsl:value-of select="."/></mail></xsl:for-each>
          <xsl:variable name="reg" select="f:k(f:k($knoten, 'SpecifiedTaxRegistration'), 'ID')[@schemeID and exists(node())]"/>
          <xsl:for-each select="$reg[@schemeID = 'VA'][last()]">
            <xsl:variable name="w" select="f:erstesKind(.)"/>
            <vat><xsl:if test="empty($w)"><xsl:attribute name="nil">true</xsl:attribute></xsl:if><xsl:value-of select="$w"/></vat>
          </xsl:for-each>
          <xsl:for-each select="$reg[@schemeID = 'FC'][last()]">
            <xsl:variable name="w" select="f:erstesKind(.)"/>
            <tax><xsl:if test="empty($w)"><xsl:attribute name="nil">true</xsl:attribute></xsl:if><xsl:value-of select="$w"/></tax>
          </xsl:for-each>
        </xsl:otherwise>
      </xsl:choose>
    </p>
  </xsl:function>

  <!-- UBL-Lieferpartei aus dem ersten Delivery -->
  <xsl:function name="f:lieferUBL" as="element(p)">
    <xsl:param name="d" as="element()"/>
    <p>
      <xsl:variable name="loc" select="f:km($d, 'DeliveryLocation')"/>
      <xsl:for-each select="f:k($loc, 'ID')[1][@schemeID]"><gid scheme="{@schemeID}"><xsl:value-of select="."/></gid></xsl:for-each>
      <xsl:variable name="adr" select="f:km($loc, 'Address')"/>
      <xsl:for-each select="f:k($adr, 'StreetName')[1]"><street><xsl:value-of select="."/></street></xsl:for-each>
      <xsl:for-each select="f:k($adr, 'AdditionalStreetName')[1]"><add1><xsl:value-of select="."/></add1></xsl:for-each>
      <xsl:for-each select="f:k($adr, 'CityName')[1]"><city><xsl:value-of select="."/></city></xsl:for-each>
      <xsl:for-each select="f:k($adr, 'PostalZone')[1]"><zip><xsl:value-of select="."/></zip></xsl:for-each>
      <xsl:for-each select="f:k(f:km($adr, 'Country'), 'IdentificationCode')[1]"><country><xsl:value-of select="."/></country></xsl:for-each>
      <xsl:for-each select="f:k(f:km($adr, 'AddressLine'), 'Line')[1]"><add2><xsl:value-of select="."/></add2></xsl:for-each>
      <xsl:for-each select="f:k(f:km(f:km($d, 'DeliveryParty'), 'PartyName'), 'Name')[1]"><name><xsl:value-of select="."/></name></xsl:for-each>
    </p>
  </xsl:function>

  <xsl:variable name="verkaeufer" select="f:partei(f:ueberall('SellerTradeParty') | f:ueberall('AccountingSupplierParty')/*)"/>
  <xsl:variable name="kaeufer" select="f:partei(f:ueberall('BuyerTradeParty') | f:ueberall('AccountingCustomerParty')/*)"/>
  <xsl:variable name="lieferpartei" as="element(p)?">
    <xsl:variable name="ublD" select="f:ueberall('Delivery')[1]"/>
    <xsl:variable name="ship" select="f:ueberall('ShipToTradeParty')"/>
    <xsl:sequence select="if (exists($ublD)) then f:lieferUBL($ublD) else if (exists($ship)) then f:partei($ship) else ()"/>
  </xsl:variable>

  <!-- ================================================================== -->
  <!-- Bankdaten                                                           -->
  <!-- ================================================================== -->

  <xsl:variable name="bankenCII" as="element(b)*">
    <xsl:for-each select="f:k($settlements, 'SpecifiedTradeSettlementPaymentMeans')">
      <xsl:variable name="iban" select="f:tn(f:k(f:k(., ('PayeePartyCreditorFinancialAccount', 'PayerPartyDebtorFinancialAccount')), 'IBANID')[last()])"/>
      <xsl:variable name="bic" select="f:tn(f:k(f:k(., 'PayeeSpecifiedCreditorFinancialInstitution'), 'BICID')[last()])"/>
      <b>
        <xsl:if test="exists($iban)"><xsl:attribute name="iban" select="$iban"/></xsl:if>
        <xsl:if test="exists($bic)"><xsl:attribute name="bic" select="$bic"/></xsl:if>
      </b>
    </xsl:for-each>
  </xsl:variable>

  <!-- UBL: IBAN/BIC werden zwischen den PaymentMeans nicht zurueckgesetzt -->
  <xsl:variable name="bankenUBL" as="element(b)*">
    <xsl:iterate select="f:ueberall('PaymentMeans')">
      <xsl:param name="iban" as="xs:string?" select="()"/>
      <xsl:param name="bic" as="xs:string?" select="()"/>
      <xsl:variable name="konten" select="f:k(., 'PayeeFinancialAccount')"/>
      <xsl:variable name="i2" select="(f:tn(f:k($konten, 'ID')[last()]), $iban)[1]"/>
      <xsl:variable name="b2" select="(f:tn(f:k(f:k($konten, 'FinancialInstitutionBranch'), 'ID')[last()]), $bic)[1]"/>
      <xsl:if test="exists($i2)">
        <b iban="{$i2}">
          <xsl:if test="exists($b2)"><xsl:attribute name="bic" select="$b2"/></xsl:if>
        </b>
      </xsl:if>
      <xsl:next-iteration>
        <xsl:with-param name="iban" select="$i2"/>
        <xsl:with-param name="bic" select="$b2"/>
      </xsl:next-iteration>
    </xsl:iterate>
  </xsl:variable>

  <xsl:variable name="banken" select="($bankenCII[@iban], $bankenUBL)"/>
  <!-- IBAN-Stand nach den Schleifen (fuer die Lastschrift-Entscheidung) -->
  <xsl:variable name="letzteIban" select="if (exists(f:ueberall('PaymentMeans')[f:k(f:k(., 'PayeeFinancialAccount'), 'ID')])) then 'x'
      else if (exists($bankenCII)) then string($bankenCII[last()]/@iban) else ''"/>
  <xsl:variable name="mandat" select="(f:k(f:k($settlements, 'SpecifiedTradePaymentTerms'), 'DirectDebitMandateID') | f:k(f:ueberall('PaymentMeans'), 'PaymentMandate')/*[local-name() = 'ID'])[last()]"/>
  <xsl:variable name="lastschrift" select="exists($mandat) and (if (exists(f:ueberall('PaymentMeans')[f:k(f:k(., 'PayeeFinancialAccount'), 'ID')])) then true() else exists($bankenCII[last()]/@iban))"/>

  <!-- ================================================================== -->
  <!-- Abbruchpruefungen (wo der Java-Import abbricht)                     -->
  <!-- ================================================================== -->

  <xsl:template name="pruefe">
    <xsl:variable name="summen" select="(
        (f:k(f:ueberall(('SpecifiedTradeSettlementMonetarySummation', 'SpecifiedTradeSettlementHeaderMonetarySummation')), 'GrandTotalAmount') | f:k(f:ueberall('LegalMonetaryTotal'), 'TaxInclusiveAmount'))[1],
        (f:k(f:ueberall(('SpecifiedTradeSettlementMonetarySummation', 'SpecifiedTradeSettlementHeaderMonetarySummation')), 'TaxBasisTotalAmount') | f:k(f:ueberall('LegalMonetaryTotal'), 'TaxExclusiveAmount'))[1],
        f:ueberall(('TotalPrepaidAmount', 'PrepaidAmount'))[1],
        (f:k(f:ueberall('SpecifiedTradeSettlementHeaderMonetarySummation'), 'DuePayableAmount') | f:k(f:ueberall('LegalMonetaryTotal'), 'PayableAmount'))[1])"/>
    <xsl:for-each select="$summen">
      <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="local-name(.)"/></xsl:call-template>
    </xsl:for-each>
    <!-- Durchlauf 1 (nur CII): Positionssumme und Steuersumme -->
    <xsl:if test="exists(f:ueberall(('ExchangedDocumentContext', 'SpecifiedExchangedDocumentContext')))">
      <xsl:for-each select="f:k(f:ueberall('SpecifiedTradeSettlementHeaderMonetarySummation'), 'LineTotalAmount')[1]">
        <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="'LineTotalAmount'"/></xsl:call-template>
      </xsl:for-each>
      <xsl:variable name="st" select="f:k(f:ueberall('SpecifiedTradeSettlementHeaderMonetarySummation'), 'TaxTotalAmount') | f:k(f:ueberall('TaxTotal'), 'TaxAmount')"/>
      <xsl:for-each select="$st">
        <xsl:variable name="cid" select="f:tn(@currencyID)"/>
        <xsl:if test="(exists($cid) and (lower-case($waehrung) = lower-case($cid) or lower-case($steuerWaehrung) = lower-case($cid))) or count($st) = 1">
          <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="'TaxTotalAmount'"/></xsl:call-template>
        </xsl:if>
      </xsl:for-each>
    </xsl:if>
    <xsl:for-each select="f:k(f:k(f:ueberall('ApplicableHeaderTradeSettlement'), 'TaxApplicableTradeCurrencyExchange')[1], 'ConversionRate')">
      <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="'ConversionRate'"/></xsl:call-template>
    </xsl:for-each>
    <xsl:variable name="rundung" select="string((f:k(f:ueberall('SpecifiedTradeSettlementHeaderMonetarySummation'), 'RoundingAmount') | f:k(f:ueberall('LegalMonetaryTotal'), 'PayableRoundingAmount'))[1])"/>
    <xsl:if test="$rundung != ''">
      <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:trim($rundung)"/><xsl:with-param name="was" select="'RoundingAmount'"/></xsl:call-template>
    </xsl:if>
    <!-- AdditionalReferencedDocument: Typ 50/130/916 wird je der erste gesucht; ein ungueltiger Eintrag davor bricht ab -->
    <xsl:for-each select="$agreements">
      <xsl:variable name="ards" select="f:k(., 'AdditionalReferencedDocument')"/>
      <xsl:variable name="typ" select="for $a in $ards return if (exists($a/node())) then (for $t in f:k($a, ('TypeCode', 'DocumentTypeCode'))[1] return string($t), '#null')[1] else '#null'"/>
      <xsl:variable name="schlecht" select="index-of($typ, '#null')[1]"/>
      <xsl:if test="exists($schlecht)">
        <xsl:for-each select="('50', '130', '916')">
          <xsl:if test="not(index-of($typ, current())[1] lt $schlecht)">
            <xsl:message terminate="yes">AdditionalReferencedDocument ohne Inhalt oder TypeCode</xsl:message>
          </xsl:if>
        </xsl:for-each>
      </xsl:if>
    </xsl:for-each>
    <xsl:if test="exists(f:ueberall('AttachmentBinaryObject')[not(@filename) or not(@mimeCode)])
        or (exists($zeilen) and exists(f:ueberall('EmbeddedDocumentBinaryObject')[not(@filename) or not(@mimeCode)]))">
      <xsl:message terminate="yes">Anhang ohne filename/mimeCode</xsl:message>
    </xsl:if>
    <xsl:if test="exists($rechnungsBezuege) and empty($rechnungsBezuege[1]/node())">
      <xsl:message terminate="yes">Leerer Rechnungsbezug</xsl:message>
    </xsl:if>
    <xsl:if test="exists($zeilen)">
      <!-- Nachlaesse/Zuschlaege auf Belegebene -->
      <xsl:for-each select="f:k(f:ueberall('ApplicableHeaderTradeSettlement'), 'SpecifiedTradeAllowanceCharge') | f:k($wurzel[$ubl], 'AllowanceCharge')">
        <!-- TransactionCalculator: weder Betrag noch Prozent = "percent must be set" -->
        <xsl:if test="empty(f:k(., ('ActualAmount', 'Amount', 'CalculationPercent', 'MultiplierFactorNumeric')))">
          <xsl:message terminate="yes">percent must be set (Belegebene)</xsl:message>
        </xsl:if>
        <xsl:for-each select="f:k(., ('ActualAmount', 'Amount'))[last()], f:k(., ('BasisAmount', 'BaseAmount'))[last()], f:k(., ('CalculationPercent', 'MultiplierFactorNumeric'))[last()],
            f:k(f:k(., ('CategoryTradeTax', 'TaxCategory'))[last()], ('RateApplicablePercent', 'ApplicablePercent', 'Percent'))[last()]">
          <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="local-name(.)"/></xsl:call-template>
        </xsl:for-each>
      </xsl:for-each>
      <xsl:for-each select="f:k(f:ueberall('ApplicableHeaderTradeSettlement'), 'SpecifiedLogisticsServiceCharge')">
        <xsl:variable name="betrag" select="f:k(., 'AppliedAmount')[last()]"/>
        <xsl:if test="exists($betrag)">
          <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn($betrag)"/><xsl:with-param name="was" select="'AppliedAmount'"/></xsl:call-template>
          <xsl:for-each select="f:k(f:k(., 'AppliedTradeTax')[last()], 'RateApplicablePercent')[last()]">
            <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="'RateApplicablePercent'"/></xsl:call-template>
          </xsl:for-each>
        </xsl:if>
      </xsl:for-each>
      <!-- Skontobedingungen -->
      <xsl:for-each select="f:k(f:ueberall('SpecifiedTradePaymentTerms'), 'ApplicableTradePaymentDiscountTerms')">
        <xsl:variable name="tage" as="xs:boolean*">
          <xsl:for-each select="f:k(., 'BasisPeriodMeasure')">
            <xsl:if test="not(@unitCode)">
              <xsl:message terminate="yes">BasisPeriodMeasure ohne unitCode</xsl:message>
            </xsl:if>
            <xsl:if test="@unitCode = 'DAY'">
              <xsl:if test="not(matches(f:tn(.), '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?[fFdD]?$'))">
                <xsl:message terminate="yes">BasisPeriodMeasure ungueltig</xsl:message>
              </xsl:if>
              <xsl:sequence select="true()"/>
            </xsl:if>
          </xsl:for-each>
        </xsl:variable>
        <xsl:for-each select="f:k(., 'CalculationPercent')">
          <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="f:tn(.)"/><xsl:with-param name="was" select="'CalculationPercent'"/></xsl:call-template>
        </xsl:for-each>
        <xsl:if test="empty($tage)">
          <xsl:for-each select="f:k(f:k(.., 'DueDateDateTime'), 'DateTimeString')">
            <xsl:if test="empty($rechnungsDatum) or empty(f:ymd(f:tn(.)))">
              <xsl:message terminate="yes">Skonto ohne Tage und ohne Rechnungs-/Faelligkeitsdatum</xsl:message>
            </xsl:if>
          </xsl:for-each>
        </xsl:if>
      </xsl:for-each>
      <!-- #SKONTO#-Zeilen -->
      <xsl:variable name="skontoText" select="if ($ubl) then f:trim(string(f:k(f:k($wurzel, 'PaymentTerms'), 'Note')[1]))
          else string-join(for $d in f:k(f:ueberall('SpecifiedTradePaymentTerms'), 'Description') return (if (f:trim(string($d)) != '') then f:trim(string($d)) else ()), '&#10;')"/>
      <xsl:if test="string-length($skontoText) gt 3">
        <xsl:for-each select="tokenize($skontoText, '\n')[starts-with(., '#SKONTO#')]">
          <xsl:variable name="tage" select="if (matches(., '#TAGE=.*?#', 'i')) then replace(., '^.*?#TAGE=(.*?)#.*$', '$1', 'is') else ()"/>
          <xsl:variable name="proz" select="if (matches(., '#PROZENT=.*?#', 'i')) then replace(., '^.*?#PROZENT=(.*?)#.*$', '$1', 'is') else ()"/>
          <xsl:if test="empty($tage) or empty($proz) or not(matches($tage, '^[+-]?[0-9]+$')) or not(f:istZahl($proz))">
            <xsl:message terminate="yes">#SKONTO#-Zeile nicht lesbar: <xsl:value-of select="."/></xsl:message>
          </xsl:if>
        </xsl:for-each>
      </xsl:if>
    </xsl:if>
  </xsl:template>

  <!-- ================================================================== -->
  <!-- Positionen                                                          -->
  <!-- ================================================================== -->

  <!-- Nachlass/Zuschlag einer Position: <n art="A|C" betrag="" prozent=""/> -->
  <xsl:function name="f:positionsNachlaesse" as="element(n)*">
    <xsl:param name="z" as="element()"/>
    <xsl:choose>
      <xsl:when test="$ubl">
        <xsl:for-each select="f:k($z, 'AllowanceCharge')">
          <xsl:variable name="ci" select="f:k(., 'ChargeIndicator')[1]"/>
          <xsl:if test="empty($ci)">
            <xsl:message terminate="yes">AllowanceCharge ohne ChargeIndicator</xsl:message>
          </xsl:if>
          <xsl:variable name="b" select="f:k(., 'Amount')[1]"/>
          <xsl:variable name="p" select="f:k(., 'MultiplierFactorNumeric')[1]"/>
          <n art="{if (lower-case(string($ci)) = 'false') then 'A' else 'C'}">
            <xsl:if test="exists($b)"><xsl:attribute name="betrag" select="f:zahl(string($b), 'Amount')"/></xsl:if>
            <xsl:if test="exists($p)"><xsl:attribute name="prozent" select="f:zahl(string($p), 'MultiplierFactorNumeric')"/></xsl:if>
          </n>
        </xsl:for-each>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="set" select="f:km($z, ('SpecifiedLineTradeSettlement', 'SpecifiedSupplyChainTradeSettlement'))"/>
        <xsl:for-each select="f:k($set, 'SpecifiedTradeAllowanceCharge')">
          <xsl:variable name="ci" select="f:km(., 'ChargeIndicator')"/>
          <xsl:if test="exists($ci)">
            <xsl:variable name="ind" select="f:k($ci, 'Indicator')[1]"/>
            <xsl:if test="empty($ind)">
              <xsl:message terminate="yes">ChargeIndicator ohne Indicator</xsl:message>
            </xsl:if>
            <xsl:variable name="p" select="f:k(., 'CalculationPercent')[1]"/>
            <xsl:variable name="b" select="f:k(., 'ActualAmount')[1]"/>
            <xsl:variable name="ba" select="f:k(., 'BasisAmount')[1]"/>
            <n art="{if (lower-case(string($ind)) = 'false') then 'A' else 'C'}">
              <xsl:if test="exists($b)"><xsl:attribute name="betrag" select="f:zahl(f:tn($b), 'ActualAmount')"/></xsl:if>
              <xsl:if test="exists($ba)"><xsl:attribute name="basis" select="f:zahl(f:tn($ba), 'BasisAmount')"/></xsl:if>
              <xsl:if test="exists($p)"><xsl:attribute name="prozent" select="f:zahl(f:tn($p), 'CalculationPercent')"/></xsl:if>
            </n>
          </xsl:if>
        </xsl:for-each>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:variable name="einheiten" select="map{'C62':'St', 'BAR':'bar', 'CMK':'cm2', 'GRM':'g', 'HUR':'h', 'CT':'Karton', 'KGM':'kg',
      'KPA':'kPa', 'LTR':'l', 'MTR':'m', 'MTK':'m2', 'MBAR':'mbar', 'MILE':'mi', 'MMT':'mm', 'MMWS':'mmWS', 'PAL':'Pa', 'TNE':'t'}"/>

  <xsl:template name="position">
    <xsl:param name="z" as="element()"/>
    <!-- Produkt -->
    <xsl:variable name="prodKnoten" select="if ($ubl) then f:km($z, 'Item') else f:k($z, 'SpecifiedTradeProduct')[1]"/>
    <!-- UBL: ohne Item bricht Java bei Menge oder Preisnachlass ab -->
    <xsl:variable name="hatProdukt" select="not($ubl) or exists($prodKnoten)"/>
    <!-- Preis -->
    <xsl:variable name="preisInfo" as="xs:string*">
      <xsl:choose>
        <xsl:when test="$ubl">
          <xsl:variable name="pr" select="f:km($z, 'Price')"/>
          <xsl:variable name="netto" select="f:bdOpt(f:k($pr, 'PriceAmount')[1])"/>
          <xsl:variable name="basis" select="f:bdOpt(f:k($pr, 'BaseQuantity')[1])"/>
          <xsl:variable name="ac" select="f:km($pr, 'AllowanceCharge')"/>
          <xsl:variable name="ci" select="f:k($ac, 'ChargeIndicator')[1]"/>
          <xsl:variable name="akt" select="f:bdOpt(f:k($ac, 'Amount')[1])"/>
          <xsl:if test="exists($ci) and exists($akt)">
            <xsl:if test="not($hatProdukt)">
              <xsl:message terminate="yes">Preisnachlass ohne Item</xsl:message>
            </xsl:if>
            <xsl:for-each select="f:k($ac, ('MultiplierFactorNumeric', 'BaseAmount'))[1]">
              <xsl:call-template name="zahlPflicht"><xsl:with-param name="s" select="string(.)"/><xsl:with-param name="was" select="local-name(.)"/></xsl:call-template>
            </xsl:for-each>
          </xsl:if>
          <xsl:sequence select="(($netto, '0')[1], string(exists($netto)), ($basis, '')[1], if (exists($ci) and exists($akt)) then (if (lower-case(string($ci)) = 'true') then 'C' else 'A', $akt) else ())"/>
        </xsl:when>
        <xsl:otherwise>
          <xsl:variable name="agr" select="f:km($z, ('SpecifiedLineTradeAgreement', 'SpecifiedSupplyChainTradeAgreement'))"/>
          <xsl:variable name="np" select="f:km($agr, 'NetPriceProductTradePrice')"/>
          <xsl:variable name="netto" select="f:bdOpt(f:k($np, 'ChargeAmount')[1])"/>
          <xsl:variable name="basis" select="f:bdOpt(f:k($np, 'BasisQuantity')[1])"/>
          <xsl:variable name="ac" select="f:km(f:km($agr, 'GrossPriceProductTradePrice'), 'AppliedTradeAllowanceCharge')"/>
          <xsl:variable name="ci" select="f:k($ac, 'ChargeIndicator')[1]"/>
          <xsl:variable name="akt" select="f:bdOpt(f:k($ac, 'ActualAmount')[1])"/>
          <xsl:sequence select="(($netto, '0')[1], string(exists($netto)), ($basis, '')[1], if (exists($ci) and exists($akt)) then (if (string($ci) = 'true') then 'C' else 'A', $akt) else ())"/>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="nettoText" select="$preisInfo[1]"/>
    <xsl:variable name="basisText" select="$preisInfo[3][. != '']"/>
    <!-- Preis nach Bruttopreis-Ausgleich: (Wert, Skala) -->
    <xsl:variable name="preisWert" select="if (count($preisInfo) ge 5)
        then (if ($preisInfo[4] = 'C') then f:wert($nettoText) - f:wert($preisInfo[5]) else f:wert($nettoText) + f:wert($preisInfo[5]))
        else f:wert($nettoText)"/>
    <xsl:variable name="preisSkala" select="if (count($preisInfo) ge 5) then max((f:skala($nettoText), f:skala($preisInfo[5]))) else f:skala($nettoText)"/>
    <xsl:variable name="preisText" select="if (count($preisInfo) ge 5) then f:bd($preisWert, $preisSkala) else $nettoText"/>
    <!-- Menge und Einheit -->
    <xsl:variable name="mengenKnoten" select="if ($ubl) then f:k($z, ('InvoicedQuantity', 'CreditedQuantity'))[1]
        else f:k(f:km($z, ('SpecifiedLineTradeDelivery', 'SpecifiedSupplyChainTradeDelivery')), ('BilledQuantity', 'RequestedQuantity', 'DespatchedQuantity'))[1]"/>
    <xsl:variable name="menge" select="for $m in $mengenKnoten return f:zahl(f:tn($m), local-name($m))"/>
    <xsl:if test="$ubl and exists($mengenKnoten) and (not($hatProdukt) or empty($mengenKnoten/@unitCode))">
      <xsl:message terminate="yes">Menge ohne unitCode oder ohne Item</xsl:message>
    </xsl:if>
    <xsl:variable name="einheitCode" select="string($mengenKnoten/@unitCode)"/>
    <!-- Nachlaesse -->
    <xsl:variable name="nachlaesse" select="f:positionsNachlaesse($z)"/>
    <xsl:variable name="beitraege" as="xs:string*">
      <xsl:for-each select="$nachlaesse">
        <xsl:choose>
          <xsl:when test="@betrag"><xsl:sequence select="if (@art = 'A') then string(@betrag) else ()"/></xsl:when>
          <xsl:when test="@prozent">
            <xsl:if test="empty($menge)">
              <xsl:message terminate="yes">Prozent-Nachlass ohne Menge</xsl:message>
            </xsl:if>
            <xsl:if test="@art = 'A'">
              <xsl:variable name="d" select="f:div(f:wert(@prozent), 100, 18)"/>
              <xsl:sequence select="f:bd($preisWert * $d * f:wert($menge), $preisSkala + 18 + f:skala($menge))"/>
            </xsl:if>
          </xsl:when>
          <xsl:otherwise>
            <xsl:message terminate="yes">percent must be set</xsl:message>
          </xsl:otherwise>
        </xsl:choose>
      </xsl:for-each>
    </xsl:variable>
    <item>
      <amounts>
        <net><xsl:value-of select="$preisText"/></net>
        <packageQuantity><xsl:value-of select="($basisText, '1')[1]"/></packageQuantity>
        <xsl:if test="exists($nachlaesse[@art = 'A'])">
          <discountAmount>
            <xsl:value-of select="f:bd(sum(for $b in $beitraege return f:wert($b)), max((0, for $b in $beitraege return f:skala($b))))"/>
          </discountAmount>
        </xsl:if>
        <!-- Java legt immer ein Produkt an (UBL ohne Item: leeres Produkt) -->
        <xsl:variable name="satz" select="if ($ubl) then f:bdOpt(f:k(f:km($prodKnoten, 'ClassifiedTaxCategory'), 'Percent')[1])
            else f:bdOpt(f:k(f:km(f:km($z, ('SpecifiedLineTradeSettlement', 'SpecifiedSupplyChainTradeSettlement')), 'ApplicableTradeTax'), ('RateApplicablePercent', 'ApplicablePercent'))[1])"/>
        <tax>
          <xsl:choose>
            <xsl:when test="exists($satz)"><taxRate><xsl:value-of select="$satz"/></taxRate></xsl:when>
            <xsl:otherwise><taxRate nil="true"/></xsl:otherwise>
          </xsl:choose>
        </tax>
      </amounts>
      <xsl:variable name="attr" as="element(a)*">
        <xsl:for-each select="f:k($prodKnoten, 'ApplicableProductCharacteristic')">
          <xsl:variable name="key" select="f:k(., 'Description')[1]"/>
          <xsl:variable name="val" select="f:k(., 'Value')[1]"/>
          <xsl:if test="exists($key) and exists($val)"><a k="{$key}" v="{$val}"/></xsl:if>
        </xsl:for-each>
        <xsl:for-each select="f:km($prodKnoten, 'AdditionalItemProperty')">
          <xsl:variable name="key" select="f:k(., 'Name')[1]"/>
          <xsl:variable name="val" select="f:k(., 'Value')[1]"/>
          <xsl:if test="exists($key) and exists($val)"><a k="{$key}" v="{$val}"/></xsl:if>
        </xsl:for-each>
      </xsl:variable>
      <xsl:variable name="zoll" select="($attr[@k = 'Zolltarifnr.'][last()]/@v, $attr[@k = 'Customs tariff number'][last()]/@v)[1]"/>
      <xsl:variable name="vk" select="if ($ubl) then f:k(f:km($prodKnoten, 'SellersItemIdentification'), 'ID')[1] else f:k($prodKnoten, 'SellerAssignedID')[1]"/>
      <xsl:variable name="kk" select="if ($ubl) then f:k(f:km($prodKnoten, 'BuyersItemIdentification'), 'ID')[1] else f:k($prodKnoten, 'BuyerAssignedID')[1]"/>
      <xsl:variable name="herkunft" select="f:k(f:km($prodKnoten, 'OriginTradeCountry'), 'ID')[1]"/>
      <masterData>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'articleNumber'"/><xsl:with-param name="v" select="$vk ! string(.)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'customerArticleNumber'"/><xsl:with-param name="v" select="$kk ! string(.)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'countryOfOrigin'"/><xsl:with-param name="v" select="$herkunft ! string(.)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'customsTariffNumber'"/><xsl:with-param name="v" select="$zoll ! string(.)"/></xsl:call-template>
      </masterData>
      <text>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'name'"/><xsl:with-param name="v" select="f:k($prodKnoten, 'Name')[1] ! string(.)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'text'"/><xsl:with-param name="v" select="f:k($prodKnoten, 'Description')[1] ! string(.)"/></xsl:call-template>
      </text>
      <xsl:choose>
        <xsl:when test="exists($menge)"><quantity><xsl:value-of select="$menge"/></quantity></xsl:when>
        <xsl:otherwise><quantity nil="true"/></xsl:otherwise>
      </xsl:choose>
      <unit><xsl:value-of select="if (exists($mengenKnoten/@unitCode) and map:contains($einheiten, $einheitCode)) then $einheiten($einheitCode) else 'St'"
          xmlns:map="http://www.w3.org/2005/xpath-functions/map"/></unit>
    </item>
  </xsl:template>

  <!-- ================================================================== -->
  <!-- Ausgabe                                                             -->
  <!-- ================================================================== -->

  <!-- Feld setzen: Wert oder nil (= null) -->
  <xsl:template name="feld">
    <xsl:param name="n" as="xs:string"/>
    <xsl:param name="v" as="xs:string?"/>
    <xsl:element name="{$n}">
      <xsl:choose>
        <xsl:when test="exists($v)"><xsl:value-of select="$v"/></xsl:when>
        <xsl:otherwise><xsl:attribute name="nil">true</xsl:attribute></xsl:otherwise>
      </xsl:choose>
    </xsl:element>
  </xsl:template>

  <xsl:function name="f:pw" as="xs:string?">
    <xsl:param name="e" as="element()?"/>
    <xsl:sequence select="if (exists($e) and not($e/@nil = 'true')) then string($e) else ()"/>
  </xsl:function>

  <!-- convertTradePartyToAddress -->
  <xsl:template name="adresse">
    <xsl:param name="el" as="xs:string"/>
    <xsl:param name="p" as="element(p)"/>
    <xsl:param name="banken" as="element(b)*"/>
    <xsl:element name="{$el}">
      <xsl:if test="$p/gid/@scheme = '0088'"><glnId><xsl:value-of select="$p/gid"/></glnId></xsl:if>
      <xsl:if test="$p/gid/@scheme = '0060'"><duns><xsl:value-of select="$p/gid"/></duns></xsl:if>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'companyName1'"/><xsl:with-param name="v" select="f:pw($p/name)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'companyName2'"/><xsl:with-param name="v" select="f:pw($p/add1)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'companyName3'"/><xsl:with-param name="v" select="f:pw($p/add2)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'street'"/><xsl:with-param name="v" select="f:pw($p/street)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'city'"/><xsl:with-param name="v" select="f:pw($p/city)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'postalCode'"/><xsl:with-param name="v" select="f:pw($p/zip)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'countryIso'"/><xsl:with-param name="v" select="f:pw($p/country)"/></xsl:call-template>
      <xsl:variable name="mail" select="if ($p/mail/@scheme = 'EM') then string($p/mail) else ()"/>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'email'"/>
        <xsl:with-param name="v" select="if (exists($mail)) then $mail else if (exists($p/k)) then f:pw($p/k/email) else ()"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'vatId'"/><xsl:with-param name="v" select="f:pw($p/vat)"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="n" select="'taxNumber'"/><xsl:with-param name="v" select="f:pw($p/tax)"/></xsl:call-template>
      <xsl:if test="exists($banken)">
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'iban'"/><xsl:with-param name="v" select="$banken[1]/@iban ! string(.)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'bic'"/><xsl:with-param name="v" select="$banken[1]/@bic ! string(.)"/></xsl:call-template>
      </xsl:if>
      <xsl:if test="exists($p/k)">
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'name'"/><xsl:with-param name="v" select="f:pw($p/k/name)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'phone'"/><xsl:with-param name="v" select="f:pw($p/k/phone)"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'fax'"/><xsl:with-param name="v" select="f:pw($p/k/fax)"/></xsl:call-template>
      </xsl:if>
    </xsl:element>
  </xsl:template>

  <xsl:template match="/">
    <xsl:call-template name="pruefe"/>
    <xsl:variable name="bankVerkaeufer" select="if ($lastschrift) then () else $banken"/>
    <xsl:variable name="bankKaeufer" select="if ($lastschrift) then $banken else ()"/>
    <invoice version="3">
      <xsl:call-template name="adresse">
        <xsl:with-param name="el" select="'sellerAddress'"/><xsl:with-param name="p" select="$verkaeufer"/><xsl:with-param name="banken" select="$bankVerkaeufer"/>
      </xsl:call-template>
      <xsl:call-template name="adresse">
        <xsl:with-param name="el" select="'customerAddress'"/><xsl:with-param name="p" select="$kaeufer"/><xsl:with-param name="banken" select="$bankKaeufer"/>
      </xsl:call-template>
      <xsl:if test="exists($lieferpartei)">
        <xsl:call-template name="adresse">
          <xsl:with-param name="el" select="'deliveryAddress'"/><xsl:with-param name="p" select="$lieferpartei"/><xsl:with-param name="banken" select="()"/>
        </xsl:call-template>
        <xsl:call-template name="adresse">
          <xsl:with-param name="el" select="'manualDeliveryAddress'"/><xsl:with-param name="p" select="$lieferpartei"/><xsl:with-param name="banken" select="()"/>
        </xsl:call-template>
      </xsl:if>
      <xsl:call-template name="adresse">
        <xsl:with-param name="el" select="'invoiceAddress'"/><xsl:with-param name="p" select="$kaeufer"/><xsl:with-param name="banken" select="$bankKaeufer"/>
      </xsl:call-template>
      <xsl:if test="exists($verkaeufer/k)">
        <processor>
          <xsl:call-template name="feld"><xsl:with-param name="n" select="'name'"/><xsl:with-param name="v" select="f:pw($verkaeufer/k/name)"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="n" select="'phone'"/><xsl:with-param name="v" select="f:pw($verkaeufer/k/phone)"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="n" select="'fax'"/><xsl:with-param name="v" select="f:pw($verkaeufer/k/fax)"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="n" select="'email'"/><xsl:with-param name="v" select="f:pw($verkaeufer/k/email)"/></xsl:call-template>
        </processor>
      </xsl:if>
      <metadata>
        <invoiceNumber><xsl:value-of select="$nummer"/></invoiceNumber>
        <currency><xsl:value-of select="$waehrung"/></currency>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'customerOrderNumber'"/><xsl:with-param name="v" select="$kundenBestellNr"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'orderNumber'"/><xsl:with-param name="v" select="$auftragsNr"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'originalInvoice'"/>
          <xsl:with-param name="v" select="if (exists($rechnungsBezuege)) then f:refId($rechnungsBezuege[1]) else ()"/></xsl:call-template>
        <invoiceTypePa>
          <xsl:value-of select="if (empty($typCode)) then 'RE' else if ($typCode = '326') then 'TS' else if ($typCode = '381') then 'G' else 'R'"/>
        </invoiceTypePa>
        <xsl:if test="exists($rechnungsDatum)">
          <additionalData><entry key="INVOICE_DATE"><xsl:value-of select="$rechnungsDatum"/></entry></additionalData>
        </xsl:if>
        <xsl:if test="exists($lieferDatum)"><deliveryDate><xsl:value-of select="$lieferDatum"/></deliveryDate></xsl:if>
        <xsl:if test="exists($bestellDatum)"><orderDate><xsl:value-of select="$bestellDatum"/></orderDate></xsl:if>
      </metadata>
      <xsl:variable name="zb" select="f:k($settlements, 'SpecifiedTradePaymentTerms')[1]"/>
      <xsl:if test="exists($zb)">
        <paymentTerms>
          <xsl:call-template name="feld"><xsl:with-param name="n" select="'paymentTermsText'"/>
            <xsl:with-param name="v" select="f:k($zb, 'Description')[last()] ! string(.)"/></xsl:call-template>
          <xsl:variable name="dd" select="f:k(f:k($zb, 'DueDateDateTime'), 'DateTimeString')[last()]"/>
          <xsl:variable name="faellig" select="if (exists($dd)) then f:ymd(f:tn($dd)) else ()"/>
          <xsl:if test="exists($faellig)">
            <valueDate><xsl:value-of select="$faellig"/></valueDate>
            <additionalData><entry key="NETTODATUM"><xsl:value-of select="$faellig"/></entry></additionalData>
          </xsl:if>
        </paymentTerms>
      </xsl:if>
      <!-- Texte: UBL-Notizen (AAI), dann CII-Notizen; spaetere ueberschreiben fruehere -->
      <xsl:variable name="notizen" as="element(t)*">
        <xsl:for-each select="f:k($wurzel[$ubl], 'Note')">
          <xsl:if test="string(.) != ''"><t slot="standardText"><xsl:value-of select="."/></t></xsl:if>
        </xsl:for-each>
        <xsl:for-each select="f:k($exchDocs, 'IncludedNote')">
          <xsl:variable name="inhalt" select="f:tn(f:k(., 'Content')[last()])"/>
          <xsl:variable name="code" select="(f:tn(f:k(., 'SubjectCode')[last()]), '')[1]"/>
          <xsl:if test="exists($inhalt) and $inhalt != ''">
            <t slot="{if ($code = 'AAI') then 'standardText' else if ($code = 'REG') then 'footerText' else if ($code = 'AAB') then 'customerText' else 'freeText'}"><xsl:value-of select="$inhalt"/></t>
          </xsl:if>
        </xsl:for-each>
      </xsl:variable>
      <xsl:if test="exists($notizen)">
        <texts>
          <xsl:for-each-group select="$notizen" group-by="@slot">
            <xsl:element name="{current-grouping-key()}"><xsl:value-of select="current-group()[last()]"/></xsl:element>
          </xsl:for-each-group>
        </texts>
      </xsl:if>
      <eInvoiceData>
        <xsl:call-template name="feld"><xsl:with-param name="n" select="'routeId'"/><xsl:with-param name="v" select="$leitwegId"/></xsl:call-template>
      </eInvoiceData>
      <xsl:if test="exists($zeilen)">
        <items>
          <xsl:for-each select="$zeilen">
            <xsl:call-template name="position"><xsl:with-param name="z" select="."/></xsl:call-template>
          </xsl:for-each>
        </items>
      </xsl:if>
    </invoice>
  </xsl:template>
</xsl:stylesheet>
