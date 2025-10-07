module Main exposing (init, main, update, view)

import Browser
import Dict
import Html
import Html.Attributes
import Html.Events
import Http
import Json.Decode
import Process
import Task


type alias Flags =
    ()


init : Flags -> ( Model, Cmd Msg )
init _ =
    ( Model "" [] [] Nothing SelectTitlesView "" [] Dict.empty, Cmd.batch [ getBookInfo, getSimilarBooks ] )


main : Program Flags Model Msg
main =
    Browser.element
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.none


type View
    = SelectTitlesView
    | ResultsView


type alias Model =
    { search : String
    , searchResults : List Book
    , selectedTitles : List Book
    , result : Maybe R
    , currentView : View
    , searchRequestTrackerId : String
    , books : List Book
    , similarBooks : Dict.Dict String (List Int)
    }


type alias R =
    { similarUsers : List SimilarUser
    , mostCommonBooks : List Book
    }


type alias SimilarUser =
    { userId : Int, books : List Book, inCommon : Int }


getBookInfo : Cmd Msg
getBookInfo =
    Http.get { url = "./data/books.json", expect = Http.expectJson Books (Json.Decode.list bookDecoder) }


getSimilarBooks : Cmd Msg
getSimilarBooks =
    Http.get { url = "./data/similar_books2.json", expect = Http.expectJson SimilarBooks (Json.Decode.dict (Json.Decode.list Json.Decode.int)) }


type alias Book =
    { id : Int, title : String, author : String, popularity : Int }


bookDecoder : Json.Decode.Decoder Book
bookDecoder =
    Json.Decode.map4 Book
        (Json.Decode.index 0 Json.Decode.int)
        (Json.Decode.index 1 Json.Decode.string)
        (Json.Decode.index 2 Json.Decode.string)
        (Json.Decode.index 3 Json.Decode.int)


type Msg
    = Search String
    | DoSearch String
    | Toggle Book
    | FetchResults
    | ShowTitleSelectionView
    | ShowResultView
    | Books (Result Http.Error (List Book))
    | SimilarBooks (Result Http.Error (Dict.Dict String (List Int)))


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Books result ->
            case result of
                Ok b ->
                    ( { model | books = b }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        SimilarBooks result ->
            case result of
                Ok s ->
                    ( { model | similarBooks = s }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Search query ->
            ( { model | search = query }
            , if String.length query > 3 then
                Process.sleep 500 |> Task.perform (\_ -> DoSearch query)

              else
                Cmd.none
            )

        DoSearch query ->
            if model.search /= query then
                ( model, Cmd.none )

            else
                let
                    query_ =
                        String.toUpper query

                    results =
                        model.books
                            |> List.filter
                                (\{ title, author } ->
                                    String.contains query_ (String.toUpper title) || String.contains query_ (String.toUpper author)
                                )
                            |> List.sortBy (negate << .popularity)
                            |> List.take 20
                in
                ( { model | searchResults = results }, Cmd.none )

        Toggle value ->
            if List.member value model.selectedTitles then
                ( { model | selectedTitles = List.filter ((/=) value) model.selectedTitles }, Cmd.none )

            else
                ( { model | selectedTitles = value :: model.selectedTitles }, Cmd.none )

        FetchResults ->
            let
                mostCommon =
                    model.selectedTitles
                        |> List.filterMap (\x -> Dict.get (String.fromInt x.id) model.similarBooks)
                        |> Debug.log "similar"
                        |> List.concat
                        |> List.foldr
                            (\id acc ->
                                Dict.update id
                                    (\existing ->
                                        case existing of
                                            Just v ->
                                                Just (v + 1)

                                            Nothing ->
                                                Just 1
                                    )
                                    acc
                            )
                            Dict.empty
                        |> Dict.toList
                        |> Debug.log "similar"
                        |> List.sortBy (Tuple.second >> negate)
                        |> List.take 5
                        |> Debug.log "results"
                        |> List.filterMap (\( id, _ ) -> find (\b -> b.id == id) model.books)
            in
            ( { model | result = Just { mostCommonBooks = mostCommon, similarUsers = [] }, currentView = ResultsView }
            , Cmd.none
            )

        ShowTitleSelectionView ->
            ( { model | currentView = SelectTitlesView }, Cmd.none )

        ShowResultView ->
            ( { model | currentView = ResultsView }, Cmd.none )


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



-- VIEW


view : Model -> Html.Html Msg
view model =
    case model.currentView of
        SelectTitlesView ->
            selectTitlesView model

        ResultsView ->
            Maybe.map (resultView (List.length model.selectedTitles)) model.result |> Maybe.withDefault (Html.text "")


resultView : Int -> R -> Html.Html Msg
resultView selectedBooks { mostCommonBooks, similarUsers } =
    Html.div [ Html.Attributes.style "overflow" "hidden" ]
        [ Html.p [] [ Html.text <| "Based on the " ++ String.fromInt selectedBooks ++ " books you've selected, these books have been read the most by users most similar to you!" ]
        , Html.div [ Html.Attributes.style "display" "flex", Html.Attributes.style "gap" "10px" ]
            (List.map bookLink mostCommonBooks)
        , Html.div [ Html.Attributes.style "border-top" "2px solid #ccc", Html.Attributes.style "padding-top" "10px", Html.Attributes.style "overflow" "auto", Html.Attributes.style "margin-top" "10px" ]
            [ Html.ul []
                (List.map
                    (\{ userId, inCommon, books } ->
                        Html.li []
                            [ Html.text <| String.fromInt userId ++ " had " ++ String.fromInt inCommon ++ " books in common with you. Here are some of their other favorites"
                            , Html.ul [] (List.map bookLink books |> List.map (\link -> Html.li [] [ link ]))
                            ]
                    )
                    similarUsers
                )
            ]
        , Html.button
            [ Html.Attributes.style "position" "fixed", Html.Attributes.style "top" "10px", Html.Attributes.style "left" "10px", Html.Events.onClick ShowTitleSelectionView ]
            [ Html.text "Go back and change selection" ]
        ]


selectTitlesView : Model -> Html.Html Msg
selectTitlesView model =
    Html.div [ Html.Attributes.style "display" "flex", Html.Attributes.style "gap" "10px" ]
        [ Html.div []
            [ Html.label []
                [ Html.text "Search for the titles you want to find matches for:"
                , Html.br [] []
                , Html.input [ Html.Attributes.style "margin-left" "10px", Html.Attributes.type_ "text", Html.Events.onInput Search, Html.Attributes.value model.search, Html.Attributes.placeholder "Search for a book title" ] []
                ]
            , Html.button [ Html.Attributes.style "margin-left" "10px", Html.Events.onClick FetchResults, Html.Attributes.disabled (List.isEmpty model.selectedTitles) ] [ Html.text "Find matches" ]
            , case model.result of
                Just _ ->
                    Html.button [ Html.Attributes.style "margin-left" "10px", Html.Events.onClick ShowResultView ] [ Html.text "Show current result" ]

                Nothing ->
                    Html.text ""
            ]
        , titleSelector model.searchResults
        , Html.div [ Html.Attributes.class "selected-titles" ]
            [ Html.p [] [ Html.text <| "Selected titles (" ++ String.fromInt (List.length model.selectedTitles) ++ ")" ]
            , titleSelector model.selectedTitles
            ]
        ]


titleSelector : List Book -> Html.Html Msg
titleSelector books =
    Html.div [ Html.Attributes.class "title-selector" ]
        [ Html.table [ Html.Attributes.style "width" "100%" ]
            [ Html.tbody []
                (List.map
                    (\searchResult ->
                        Html.tr []
                            [ Html.td [ Html.Events.onClick (Toggle searchResult) ]
                                [ Html.text searchResult.title
                                , Html.br [] []
                                , Html.i [] [ Html.text searchResult.author ]
                                ]
                            ]
                    )
                    books
                )
            ]
        ]


bookLink : { r | id : Int, title : String, author : String } -> Html.Html msg
bookLink { id, title, author } =
    Html.span []
        [ Html.a
            [ Html.Attributes.href ("https://www.goodreads.com/book/show/" ++ String.fromInt id), Html.Attributes.target "_blank" ]
            [ Html.text title
            ]
        , Html.br [] []
        , Html.i [] [ Html.text author ]
        ]
