port module Worker exposing (main)

import Book exposing (Book)
import Dict
import Http
import Json.Decode
import Json.Encode
import SimilarBooks


type alias Model =
    { books : List Book
    , similarBooks : Dict.Dict String (List Int)
    }


type Msg
    = Books (Result Http.Error (List Book))
    | SimilarBooks (Result Http.Error (Dict.Dict String (List Int)))
    | FetchResults (List Int)
    | Search String


main : Program () Model Msg
main =
    Platform.worker
        { init = \_ -> ( Model [] Dict.empty, Cmd.batch [ getBookInfo, getSimilarBooks ] )
        , update = update
        , subscriptions =
            \_ ->
                Sub.batch
                    [ search Search
                    , getResult FetchResults
                    ]
        }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Search query ->
            let
                query_ =
                    String.toUpper query

                result =
                    model.books
                        |> List.filter
                            (\{ title, author } ->
                                String.contains query_ (String.toUpper title) || String.contains query_ (String.toUpper author)
                            )
                        |> List.sortBy (negate << .popularity)
                        |> List.take 20
            in
            ( model, searchResult (Json.Encode.list Book.encodeBook result) )

        Books result ->
            case result of
                Ok b ->
                    ( { model | books = b }
                    , if not <| Dict.isEmpty model.similarBooks then
                        returnLoaded (Json.Encode.bool True)

                      else
                        Cmd.none
                    )

                _ ->
                    ( model, Cmd.none )

        SimilarBooks result ->
            case result of
                Ok s ->
                    ( { model | similarBooks = s }
                    , if not <| List.isEmpty model.books then
                        returnLoaded (Json.Encode.bool True)

                      else
                        Cmd.none
                    )

                _ ->
                    ( model, Cmd.none )

        FetchResults bookIds ->
            let
                mostCommon =
                    bookIds
                        |> List.filterMap (\x -> Dict.get (String.fromInt x) model.similarBooks)
                        |> List.concat
                        -- Remove selected books from similar result
                        |> List.filter (\x -> not <| List.member x bookIds)
                        |> List.foldr
                            countById
                            Dict.empty
                        |> Dict.toList
                        |> List.sortBy (Tuple.second >> negate)
                        |> List.take 5
                        |> List.filterMap (\( id, _ ) -> find (\b -> b.id == id) model.books)
            in
            ( model
            , returnResult (SimilarBooks.encodeRes { mostCommonBooks = mostCommon, similarUsers = [] })
            )



-- PORTS


port search : (String -> msg) -> Sub msg


port searchResult : Json.Encode.Value -> Cmd msg


port getResult : (List Int -> msg) -> Sub msg


port returnResult : Json.Encode.Value -> Cmd msg


port returnLoaded : Json.Encode.Value -> Cmd msg



-- HELPERS


getBookInfo : Cmd Msg
getBookInfo =
    Http.get { url = "./data/books.json", expect = Http.expectJson Books (Json.Decode.list Book.apiDecoder) }


getSimilarBooks : Cmd Msg
getSimilarBooks =
    Http.get { url = "./data/similar_books3.json", expect = Http.expectJson SimilarBooks (Json.Decode.dict (Json.Decode.list Json.Decode.int)) }


countById : Int -> Dict.Dict Int Int -> Dict.Dict Int Int
countById id =
    Dict.update id
        (Maybe.withDefault 0 >> (+) 1 >> Just)


find : (x -> Bool) -> List x -> Maybe x
find cond list =
    case list of
        head :: rest ->
            if cond head then
                Just head

            else
                find cond rest

        _ ->
            Nothing
