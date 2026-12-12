using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Xml;

namespace Flapline.Windows;

public static class Headlines
{
    public static readonly TimeSpan RefreshInterval = TimeSpan.FromMinutes(15);
    private const int ByteLimit = 256 * 1024;
    private static readonly HttpClient Client = new(new HttpClientHandler
    {
        AllowAutoRedirect = false,
        UseCookies = false
    })
    {
        Timeout = TimeSpan.FromSeconds(10),
        MaxResponseContentBufferSize = ByteLimit
    };

    public static Uri? RequestUri(string address)
    {
        var value = address?.Trim();
        if (string.IsNullOrEmpty(value) || value.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)) || value.Contains('\\') ||
            !Uri.TryCreate(value, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps ||
            uri.Host.Length == 0 || uri.Port <= 0 || uri.UserInfo.Length != 0 || uri.Fragment.Length != 0 ||
            value.StartsWith("https://@", StringComparison.OrdinalIgnoreCase)) return null;
        return uri;
    }

    public static async Task<string[]?> LoadAsync(string address, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        if (RequestUri(address) is not { } uri) return null;
        try
        {
            using var response = await Client.GetAsync(uri, token).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode) return null;
            var bytes = await response.Content.ReadAsByteArrayAsync(token).ConfigureAwait(false);
            token.ThrowIfCancellationRequested();
            var result = Titles(bytes);
            token.ThrowIfCancellationRequested();
            return result;
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!token.IsCancellationRequested) { return null; }
    }

    public static string[]? Titles(byte[] bytes)
    {
        if (bytes.Length > ByteLimit) return null;
        var settings = new XmlReaderSettings
        {
            DtdProcessing = DtdProcessing.Prohibit,
            XmlResolver = null,
            MaxCharactersInDocument = ByteLimit
        };
        try
        {
            var xml = new UTF8Encoding(false, true).GetString(bytes).TrimStart('\uFEFF');
            using var reader = XmlReader.Create(new StringReader(xml), settings);
            var titles = new List<string>();
            var path = new string[32];
            var text = new StringBuilder();
            int? titleDepth = null;
            while (reader.Read())
            {
                if (reader.NodeType == XmlNodeType.Element)
                {
                    if (reader.Depth >= path.Length) return null;
                    path[reader.Depth] = reader.LocalName;
                    if (!reader.IsEmptyElement && titles.Count < 50 &&
                        reader.NamespaceURI is "" or "http://www.w3.org/2005/Atom" or "http://purl.org/rss/1.0/" &&
                        path.AsSpan(0, reader.Depth + 1) is
                            ["rss", "channel", "item", "title"] or ["feed", "entry", "title"] or ["RDF", "item", "title"])
                    {
                        titleDepth = reader.Depth;
                        text.Clear();
                    }
                }
                else if (titleDepth != null && reader.NodeType is XmlNodeType.Text or XmlNodeType.CDATA
                    or XmlNodeType.Whitespace or XmlNodeType.SignificantWhitespace)
                    text.Append(reader.Value);
                else if (reader.NodeType == XmlNodeType.EndElement && reader.Depth == titleDepth)
                {
                    titleDepth = null;
                    var plain = Regex.Replace(text.ToString(), "</?[A-Za-z][^<>]*>", " ");
                    var title = new StringInfo(Regex.Replace(plain, @"\s+", " ").Trim());
                    if (title.LengthInTextElements > 0)
                        titles.Add(title.SubstringByTextElements(0, Math.Min(256, title.LengthInTextElements)));
                }
            }
            return titles.Count == 0 ? null : titles.ToArray();
        }
        catch (XmlException) { return null; }
        catch (DecoderFallbackException) { return null; }
    }
}
